//
//  PTYService.swift
//  AppForClaude
//
//  POSIX pseudo-terminal service using openpty/posix_spawn.
//  Provides an interactive shell with async stdin/stdout/stderr.
//

import Foundation
import Dispatch

/// Manages a POSIX pseudo-terminal (PTY) running an interactive shell.
///
/// Uses `openpty()` to create the master/slave pair, `posix_spawn()` to
/// launch the shell, and `DispatchSource` for non-blocking reads on the master
/// file descriptor.
class PTYService {

    // MARK: - State

    private var masterFd: Int32 = -1
    private var slaveFd: Int32 = -1
    private var childPid: pid_t = -1

    private var readSource: DispatchSourceRead?

    /// Called on the main queue whenever the shell produces output.
    /// Delivers raw bytes so multibyte UTF-8 split across reads can be
    /// reassembled downstream.
    var onOutput: ((Data) -> Void)?

    /// Called when the shell process exits.
    var onExit: ((Int32) -> Void)?

    /// True if the shell is currently running.
    var isRunning: Bool { childPid > 0 }

    // MARK: - Lifecycle

    /// Launch an interactive shell in the given working directory.
    ///
    /// - Parameters:
    ///   - workingDirectory: The initial `cwd` for the shell.
    ///   - shellPath: Path to the shell binary (default: `/bin/zsh`).
    ///   - columns: Initial terminal width in columns.
    ///   - rows: Initial terminal height in rows.
    func start(
        workingDirectory: String? = nil,
        shellPath: String = "/bin/zsh",
        columns: UInt16 = 80,
        rows: UInt16 = 24
    ) throws {
        guard childPid <= 0 else { return } // already running

        // 1. Open a PTY pair.
        var master: Int32 = 0
        var slave: Int32 = 0
        var ws = winsize(ws_row: rows, ws_col: columns, ws_xpixel: 0, ws_ypixel: 0)

        let openResult = openpty(&master, &slave, nil, nil, &ws)
        guard openResult == 0 else {
            throw PTYError.openFailed(errno: errno)
        }

        masterFd = master
        slaveFd = slave

        // 2. Set up the child process environment using posix_spawn.
        //    We must redirect stdin/stdout/stderr to the slave fd, set the
        //    working directory, and configure the environment.

        // Set the slave as the controlling terminal.
        let sid = setsid()
        if sid == -1 {
            close()
            throw PTYError.setsidFailed(errno: errno)
        }

        var ioctlArg: Int32 = 0
        if ioctl(slave, TIOCSCTTY, &ioctlArg) == -1 {
            close()
            throw PTYError.ioctlFailed(errno: errno)
        }

        // 3. Build posix_spawn actions: redirect stdin/stdout/stderr to slave.
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawn_file_actions_adddup2(&actions, slave, STDIN_FILENO)
        posix_spawn_file_actions_adddup2(&actions, slave, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&actions, slave, STDERR_FILENO)
        if slave != STDIN_FILENO && slave != STDOUT_FILENO && slave != STDERR_FILENO {
            posix_spawn_file_actions_addclose(&actions, slave)
        }
        posix_spawn_file_actions_addclose(&actions, master)

        // 4. Build argv and envp.
        let cPath = shellPath
        let cArg0 = shellPath

        // Use a helper to keep C strings alive.
        let argStrings = [cArg0]
        let cArgs: [UnsafeMutablePointer<CChar>?] = argStrings.map { $0.withCString(strdup) }

        // Environment: inherit current env, add TERM.
        var envDict = ProcessInfo.processInfo.environment
        envDict["TERM"] = "xterm-256color"
        envDict["COLORTERM"] = "truecolor"

        // Build the C envp array.
        var envStrings: [String] = []
        for (key, value) in envDict {
            envStrings.append("\(key)=\(value)")
        }
        let cEnv: [UnsafeMutablePointer<CChar>?] = envStrings.map { $0.withCString(strdup) }

        // 5. posix_spawn.
        var pid: pid_t = 0
        let spawnResult = cArgs.withUnsafeBufferPointer { argsPtr in
            cEnv.withUnsafeBufferPointer { envPtr in
                // Build a mutable C-style argv array.
                var mutableArgs = argsPtr.map { $0 }
                return mutableArgs.withUnsafeMutableBufferPointer { mutableArgsPtr in
                    posix_spawn(&pid, cPath, &actions, nil, mutableArgsPtr.baseAddress!, envPtr.baseAddress!)
                }
            }
        }

        // Clean up the duplicated C strings.
        for ptr in cArgs { free(ptr) }
        for ptr in cEnv { free(ptr) }
        posix_spawn_file_actions_destroy(&actions)

        guard spawnResult == 0 else {
            close()
            throw PTYError.spawnFailed(errno: spawnResult)
        }

        childPid = pid

        // Close the slave fd in the parent — only the child uses it.
        Darwin.close(slave)
        slaveFd = -1

        // 6. Set up async reads from the master fd.
        let readQueue = DispatchQueue(label: "com.appforclaude.pty.read", qos: .userInteractive)
        let source = DispatchSource.makeReadSource(fileDescriptor: masterFd, queue: readQueue)

        source.setEventHandler { [weak self] in
            guard let self = self else { return }
            var buffer = [UInt8](repeating: 0, count: 4096)
            let bytesRead = Darwin.read(self.masterFd, &buffer, buffer.count)

            if bytesRead > 0 {
                let data = Data(bytes: buffer, count: bytesRead)
                DispatchQueue.main.async {
                    self.onOutput?(data)
                }
            } else if bytesRead == 0 {
                // EOF — shell exited.
                self.handleChildExit()
            }
        }

        source.setCancelHandler { [weak self] in
            self?.handleChildExit()
        }

        readSource = source
        source.resume()

        // 7. Monitor child exit.
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var status: Int32 = 0
            waitpid(pid, &status, 0)
            self?.handleChildExit()
        }
    }

    /// Send raw input to the shell's stdin.
    func writeInput(_ text: String) {
        guard masterFd >= 0, let data = text.data(using: .utf8) else { return }
        data.withUnsafeBytes { ptr in
            _ = Darwin.write(masterFd, ptr.baseAddress!, data.count)
        }
    }

    /// Send a line of text (appends newline).
    func sendLine(_ text: String) {
        writeInput(text + "\n")
    }

    /// Send raw bytes (for special keys, escape sequences, etc.).
    func sendRaw(_ data: Data) {
        guard masterFd >= 0 else { return }
        data.withUnsafeBytes { ptr in
            _ = Darwin.write(masterFd, ptr.baseAddress!, data.count)
        }
    }

    /// Send a key combination: Ctrl+C, Ctrl+D, etc.
    func sendSignal(_ signal: Int32) {
        guard childPid > 0 else { return }
        // Send signal to the foreground process group.
        let fgp = tcgetpgrp(masterFd)
        if fgp > 0 {
            killpg(fgp, signal)
        } else {
            kill(childPid, signal)
        }
    }

    /// Send SIGINT (Ctrl+C).
    func sendInterrupt() {
        sendSignal(SIGINT)
    }

    /// Send EOF (Ctrl+D).
    func sendEOF() {
        writeInput("\u{04}")
    }

    /// Resize the terminal.
    func resize(columns: UInt16, rows: UInt16) {
        guard masterFd >= 0 else { return }
        var ws = winsize(ws_row: rows, ws_col: columns, ws_xpixel: 0, ws_ypixel: 0)
        _ = ioctl(masterFd, TIOCSWINSZ, &ws)
    }

    /// Terminate the shell process.
    func terminate() {
        guard childPid > 0 else { return }

        // Send SIGHUP first, then SIGKILL after a short delay.
        kill(childPid, SIGHUP)

        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            if self.childPid > 0 {
                kill(self.childPid, SIGKILL)
            }
        }
    }

    /// Restart the shell.
    func restart(workingDirectory: String? = nil, shellPath: String = "/bin/zsh") throws {
        terminate()
        close()
        try start(workingDirectory: workingDirectory, shellPath: shellPath)
    }

    /// Clean up all file descriptors and sources.
    func close() {
        readSource?.cancel()
        readSource = nil

        if masterFd >= 0 {
            Darwin.close(masterFd)
            masterFd = -1
        }
        if slaveFd >= 0 {
            Darwin.close(slaveFd)
            slaveFd = -1
        }
        childPid = -1
    }

    deinit {
        close()
    }

    // MARK: - Private

    private func handleChildExit() {
        let pid = childPid
        childPid = -1

        readSource?.cancel()
        readSource = nil

        if masterFd >= 0 {
            Darwin.close(masterFd)
            masterFd = -1
        }

        DispatchQueue.main.async { [weak self] in
            self?.onExit?(pid > 0 ? 0 : -1)
        }
    }
}

// MARK: - Errors

enum PTYError: Error, LocalizedError {
    case openFailed(errno: Int32)
    case setsidFailed(errno: Int32)
    case ioctlFailed(errno: Int32)
    case spawnFailed(errno: Int32)

    var errorDescription: String? {
        switch self {
        case .openFailed(let errno):
            return "Failed to open PTY: errno \(errno)"
        case .setsidFailed(let errno):
            return "Failed to create session: errno \(errno)"
        case .ioctlFailed(let errno):
            return "Failed to set controlling terminal: errno \(errno)"
        case .spawnFailed(let errno):
            return "Failed to spawn shell: errno \(errno)"
        }
    }
}
