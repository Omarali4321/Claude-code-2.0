//
//  ClaudeCodeService.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

/// Service for communicating with the Claude Code CLI.
///
/// Drives `claude` in non-interactive print mode (`-p`) with
/// `--output-format stream-json --verbose`, which emits newline-delimited
/// JSON events as the assistant responds. Each app session maps to a Claude
/// Code session, resumed with `--resume <session_id>` for conversation
/// continuity.
///
/// Environment (ANTHROPIC_BASE_URL, ANTHROPIC_AUTH_TOKEN, …) is preserved
/// from the launching process so the existing OmniRoute setup is untouched.
class ClaudeCodeService {

    private var activeSessions: [UUID: ClaudeCodeSession] = [:]

    // MARK: - Session Management

    func startSession(projectPath: String, sessionId: UUID, resumeSessionId: String? = nil) async throws {
        if activeSessions[sessionId] == nil {
            activeSessions[sessionId] = ClaudeCodeSession(
                projectPath: projectPath,
                resumeSessionId: resumeSessionId
            )
        }
    }

    /// Returns the real Claude Code session id captured for an app session, if any.
    /// Used to persist session continuity across app launches.
    func claudeSessionId(for sessionId: UUID) -> String? {
        activeSessions[sessionId]?.claudeSessionId
    }

    func sendMessage(
        _ message: String,
        sessionId: UUID,
        onOutput: @escaping (String) -> Void,
        onThinking: ((String) -> Void)? = nil,
        onToolUse: ((ToolUse) -> Void)? = nil,
        onTerminalOutput: ((String) -> Void)? = nil,
        onComplete: @escaping (String?) -> Void
    ) async throws {
        guard let session = activeSessions[sessionId] else {
            throw ClaudeCodeError.sessionNotFound
        }

        try session.sendMessage(
            message,
            onOutput: onOutput,
            onThinking: onThinking,
            onToolUse: onToolUse,
            onTerminalOutput: onTerminalOutput,
            onComplete: onComplete
        )
    }

    func stopSession(sessionId: UUID) async throws {
        activeSessions[sessionId]?.terminate()
        activeSessions.removeValue(forKey: sessionId)
    }

    /// Terminate the running Claude process for a session, if any.
    func terminateProcess(for sessionId: UUID) {
        activeSessions[sessionId]?.terminate()
    }
}

// MARK: - Claude Code Session

private class ClaudeCodeSession {
    let projectPath: String

    /// The real Claude Code session id, used to resume on later messages.
    private(set) var claudeSessionId: String?
    private var currentRun: Process?
    private var isSending = false

    /// Tool uses seen in the current turn, keyed by their tool_use id, so a
    /// later `tool_result` event can update status and attach output.
    private var pendingToolUses: [String: ToolUse] = [:]

    init(projectPath: String, resumeSessionId: String? = nil) {
        self.projectPath = projectPath
        self.claudeSessionId = resumeSessionId
    }

    func sendMessage(
        _ message: String,
        onOutput: @escaping (String) -> Void,
        onThinking: ((String) -> Void)?,
        onToolUse: ((ToolUse) -> Void)?,
        onTerminalOutput: ((String) -> Void)?,
        onComplete: @escaping (String?) -> Void
    ) throws {
        guard !isSending else {
            throw ClaudeCodeError.alreadySending
        }
        isSending = true

        let claudePath = ClaudeEnvironment.findClaudeExecutable()

        let process = Process()
        let inputPipe = Pipe()
        let outputPipe = Pipe()
        let errorPipe = Pipe()

        var arguments = [
            "-p",
            "--model", "auto",
            "--output-format", "stream-json",
            "--verbose"
        ]

        // Resume the existing Claude Code conversation when we have one.
        if let claudeSessionId {
            arguments += ["--resume", claudeSessionId]
        }

        process.executableURL = URL(fileURLWithPath: claudePath)
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: projectPath)
        process.environment = ClaudeEnvironment.processEnvironment()
        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        // Buffer for incomplete NDJSON lines arriving across reads.
        var jsonBuffer = Data()
        let lock = NSLock()

        var pendingCompletion: String?
        var didEmitCompletion = false

        let completeWith: (String?) -> Void = { result in
            // Signal completion exactly once.
            if !didEmitCompletion {
                didEmitCompletion = true
                DispatchQueue.main.async {
                    onComplete(result)
                }
            }
        }

        outputPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                return
            }

            lock.lock()
            jsonBuffer.append(data)

            // Split complete newline-delimited JSON lines from the buffer,
            // keeping any trailing partial line for the next read.
            let endsWithNewline = jsonBuffer.last == 0x0A
            let lines = jsonBuffer.split(separator: 0x0A)

            let completeLines: [Data.SubSequence]
            let remainder: Data
            if endsWithNewline {
                completeLines = Array(lines)
                remainder = Data()
            } else if let partial = lines.last {
                completeLines = Array(lines.dropLast())
                remainder = Data(partial)
            } else {
                completeLines = []
                remainder = Data()
            }
            jsonBuffer = remainder

            for line in completeLines {
                guard let json = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else {
                    continue
                }
                self.handleEvent(json,
                    onOutput: { chunk in
                        // Emit text chunks immediately to the main thread.
                        DispatchQueue.main.async {
                            onOutput(chunk)
                        }
                    },
                    onThinking: { thinking in
                        DispatchQueue.main.async {
                            onThinking?(thinking)
                        }
                    },
                    onToolUse: { toolUse in
                        DispatchQueue.main.async {
                            onToolUse?(toolUse)
                        }
                    },
                    onTerminalOutput: { output in
                        DispatchQueue.main.async {
                            onTerminalOutput?(output)
                        }
                    },
                    onResult: { result in
                        pendingCompletion = result
                    })
            }
            lock.unlock()
        }

        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let text = String(data: data, encoding: .utf8), !text.isEmpty {
                NSLog("claude stderr: %@", text)
                // Surface diagnostic output in the terminal panel.
                DispatchQueue.main.async {
                    onTerminalOutput?(text)
                }
            }
        }

        process.terminationHandler = { [weak self] terminated in
            self?.currentRun = nil
            self?.isSending = false
            outputPipe.fileHandleForReading.readabilityHandler = nil
            errorPipe.fileHandleForReading.readabilityHandler = nil

            if terminated.terminationReason == .uncaughtSignal || terminated.terminationStatus != 0 {
                if !didEmitCompletion {
                    let result = pendingCompletion
                    completeWith(result)
                }
                return
            }
            completeWith(pendingCompletion)
        }

        do {
            try process.run()
        } catch {
            isSending = false
            throw ClaudeCodeError.claudeNotFound
        }

        currentRun = process

        // Write the prompt to stdin and close it to signal EOF.
        if let data = message.data(using: .utf8) {
            try? inputPipe.fileHandleForWriting.write(contentsOf: data)
            try? inputPipe.fileHandleForWriting.write(contentsOf: Data([0x0A]))
        }
        try? inputPipe.fileHandleForWriting.close()
    }

    func terminate() {
        currentRun?.terminate()
        currentRun = nil
    }

    // MARK: - NDJSON Event Parsing

    private func handleEvent(
        _ json: [String: Any],
        onOutput: @escaping (String) -> Void,
        onThinking: ((String) -> Void)?,
        onToolUse: ((ToolUse) -> Void)?,
        onTerminalOutput: ((String) -> Void)?,
        onResult: @escaping (String?) -> Void
    ) {
        guard let type = json["type"] as? String else { return }

        switch type {
        case "system":
            // Capture the real session id for future --resume calls.
            if claudeSessionId == nil, let sessionId = json["session_id"] as? String {
                claudeSessionId = sessionId
            }

        case "assistant":
            guard let message = json["message"] as? [String: Any],
                  let content = message["content"] as? [[String: Any]] else {
                return
            }

            for block in content {
                guard let blockType = block["type"] as? String else { continue }

                switch blockType {
                case "text":
                    if let text = block["text"] as? String, !text.isEmpty {
                        onOutput(text)
                    }
                case "thinking":
                    if let thinking = block["thinking"] as? String, !thinking.isEmpty {
                        onThinking?(thinking)
                    }
                case "tool_use":
                    if let id = block["id"] as? String {
                        let toolUse = ToolUse(
                            id: id,
                            name: block["name"] as? String ?? "tool",
                            input: stringify(block["input"]),
                            result: nil,
                            status: .running
                        )
                        pendingToolUses[id] = toolUse
                        onToolUse?(toolUse)
                    }
                default:
                    break
                }
            }

        case "tool_result":
            guard let id = json["tool_use_id"] as? String,
                  var toolUse = pendingToolUses[id] else {
                return
            }
            let isError = json["is_error"] as? Bool ?? false
            let output = extractText(from: json["content"])
            toolUse.result = output
            toolUse.status = isError ? .error : .success
            pendingToolUses[id] = toolUse
            onToolUse?(toolUse)
            onTerminalOutput?(output)

        case "result":
            let result = json["result"] as? String
            onResult(result)

        default:
            break
        }
    }

    // MARK: - Event Payload Helpers

    /// Convert a tool input (arbitrary JSON) to a readable string.
    private func stringify(_ value: Any?) -> String {
        guard let value else { return "" }
        if let string = value as? String { return string }
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return String(describing: value)
        }
        return text
    }

    /// Extract human-readable text from a tool result `content` field, which
    /// may be a plain string or an array of typed blocks.
    private func extractText(from content: Any?) -> String {
        if let string = content as? String { return string }
        guard let blocks = content as? [[String: Any]] else { return "" }

        var parts: [String] = []
        for block in blocks {
            if let type = block["type"] as? String, type == "text",
               let text = block["text"] as? String {
                parts.append(text)
            }
        }
        return parts.joined(separator: "\n")
    }
}

// MARK: - Environment Helpers

enum ClaudeEnvironment {

    /// Locate the `claude` executable, checking common install roots.
    ///
    /// The "claude-free" setup is NOT a separate binary — it is a shell
    /// function that runs `claude` with OmniRoute environment variables
    /// (ANTHROPIC_BASE_URL/ANTHROPIC_AUTH_TOKEN). Processes cannot invoke a
    /// shell function, so we launch the real `claude` binary directly and let
    /// `processEnvironment()` supply the same environment the function would.
    static func findClaudeExecutable() -> String {
        let fileManager = FileManager.default

        // Respect an explicit override, then common install locations.
        if let override = ProcessInfo.processInfo.environment["CLAUDE_BIN"],
           fileManager.isExecutableFile(atPath: override) {
            return override
        }

        // The real Claude Code binary (installed at ~/.local/bin/claude).
        let claudeCandidates = [
            "\(NSHomeDirectory())/.local/bin/claude",
            "/usr/local/bin/claude",
            "/opt/homebrew/bin/claude",
            "\(NSHomeDirectory())/bin/claude",
            "\(NSHomeDirectory())/.claude/local/claude"
        ]

        for candidate in claudeCandidates where fileManager.isExecutableFile(atPath: candidate) {
            return candidate
        }

        // Fall back to `which claude` using the user's PATH.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = ["claude"]
        process.environment = ProcessInfo.processInfo.environment

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let path = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !path.isEmpty {
                return path
            }
        } catch {
            // Fall through to the final default.
        }

        return "\(NSHomeDirectory())/.local/bin/claude"
    }

    /// Build the environment for a Claude Code process.
    ///
    /// Mirrors the `claude-free` shell wrapper: route through the local
    /// OmniRoute proxy with a dummy auth token and a cleared API key so the
    /// CLI never tries to authenticate with a real Anthropic account.
    static func processEnvironment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment

        // Always route through the local OmniRoute proxy.
        environment["ANTHROPIC_BASE_URL"] = "http://127.0.0.1:20128"
        // Dummy token is what OmniRoute expects; blank API key prevents
        // real Anthropic authentication.
        environment["ANTHROPIC_AUTH_TOKEN"] = "dummy"
        environment["ANTHROPIC_API_KEY"] = ""

        // Home directory must be set so Claude Code can read ~/.claude.
        if environment["HOME"] == nil {
            environment["HOME"] = NSHomeDirectory()
        }

        // Ensure a usable PATH so the CLI can find its own tooling.
        if let currentPath = environment["PATH"], !currentPath.isEmpty {
            environment["PATH"] = currentPath
        } else {
            environment["PATH"] = "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        }

        // Silence the unknown-model warning for `auto`.
        environment["CLAUDE_CODE_DISABLE_UNKNOWN_MODEL_WINDOW_ENFORCEMENT"] = "1"

        return environment
    }
}

// MARK: - Errors

enum ClaudeCodeError: Error, LocalizedError {
    case notImplemented
    case sessionNotFound
    case communicationFailed
    case claudeNotFound
    case alreadySending
    case processTerminated

    var errorDescription: String? {
        switch self {
        case .notImplemented:
            return "This feature is not yet implemented"
        case .sessionNotFound:
            return "Claude Code session not found"
        case .communicationFailed:
            return "Failed to communicate with Claude Code CLI"
        case .claudeNotFound:
            return "Claude CLI executable not found"
        case .alreadySending:
            return "A message is already being sent"
        case .processTerminated:
            return "Claude Code process terminated unexpectedly"
        }
    }
}
