//
//  ClaudeCodeService.swift
//  AppForClaude
//
//  Backend transport that drives the real `claude` CLI over stdio.
//  Conforms to `BackendTransport` so the rest of the app is decoupled
//  from the CLI-specific details.
//
//  Environment (ANTHROPIC_BASE_URL, ANTHROPIC_AUTH_TOKEN, …) is now
//  config-driven via `AppConfiguration` — no secrets are hardcoded.
//

import Foundation

// MARK: - ClaudeCodeService

/// Concrete `BackendTransport` that spawns a `claude` CLI process per
/// message and streams NDJSON events back to the caller.
final class ClaudeCodeService: BackendTransport {

    private let configuration: AppConfiguration
    private var activeSessions: [UUID: ClaudeCodeSession] = [:]

    init(configuration: AppConfiguration = .shared) {
        self.configuration = configuration
    }

    // MARK: - BackendTransport

    func startSession(
        projectPath: String,
        sessionId: UUID,
        resumeSessionId: String? = nil
    ) async throws {
        if activeSessions[sessionId] == nil {
            activeSessions[sessionId] = ClaudeCodeSession(
                projectPath: projectPath,
                configuration: configuration,
                resumeSessionId: resumeSessionId
            )
        }
    }

    func claudeSessionId(for sessionId: UUID) -> String? {
        activeSessions[sessionId]?.claudeSessionId
    }

    func sendMessage(
        _ message: String,
        sessionId: UUID,
        onOutput: @escaping @Sendable (String) -> Void,
        onThinking: (@Sendable (String) -> Void)?,
        onToolUse: (@Sendable (ToolUse) -> Void)?,
        onTerminalOutput: (@Sendable (String) -> Void)?,
        onUsage: (@Sendable (RunUsage) -> Void)?,
        onComplete: @escaping @Sendable (String?) -> Void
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
            onUsage: onUsage,
            onComplete: onComplete
        )
    }

    func stopSession(sessionId: UUID) async throws {
        activeSessions[sessionId]?.terminate()
        activeSessions.removeValue(forKey: sessionId)
    }

    func terminateProcess(for sessionId: UUID) {
        activeSessions[sessionId]?.terminate()
    }
}

// MARK: - Claude Code Session (private)

private class ClaudeCodeSession {
    let projectPath: String
    let configuration: AppConfiguration

    private(set) var claudeSessionId: String?
    private var currentRun: Process?
    private var isSending = false

    /// Tool uses seen in the current turn, keyed by their tool_use id.
    private var pendingToolUses: [String: ToolUse] = [:]

    init(projectPath: String, configuration: AppConfiguration, resumeSessionId: String? = nil) {
        self.projectPath = projectPath
        self.configuration = configuration
        self.claudeSessionId = resumeSessionId
    }

    func sendMessage(
        _ message: String,
        onOutput: @escaping @Sendable (String) -> Void,
        onThinking: (@Sendable (String) -> Void)?,
        onToolUse: (@Sendable (ToolUse) -> Void)?,
        onTerminalOutput: (@Sendable (String) -> Void)?,
        onUsage: (@Sendable (RunUsage) -> Void)?,
        onComplete: @escaping @Sendable (String?) -> Void
    ) throws {
        guard !isSending else { throw ClaudeCodeError.alreadySending }
        isSending = true

        let claudePath = ClaudeEnvironment.findClaudeExecutable(
            override: configuration.claudeBinaryPath
        )

        let process = Process()
        let inputPipe  = Pipe()
        let outputPipe = Pipe()
        let errorPipe  = Pipe()

        var arguments: [String] = [
            "-p",
            "--model", configuration.model,
            "--output-format", "stream-json",
            "--verbose",
        ]

        // Append permission flags (mode, allowedTools, disallowedTools).
        arguments += configuration.permissionArgs

        if let claudeSessionId {
            arguments += ["--resume", claudeSessionId]
        }

        process.executableURL     = URL(fileURLWithPath: claudePath)
        process.arguments         = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: projectPath)
        process.environment       = configuration.processEnvironment()
        process.standardInput     = inputPipe
        process.standardOutput    = outputPipe
        process.standardError     = errorPipe

        // Buffer for incomplete NDJSON lines.
        var jsonBuffer = Data()
        let lock = NSLock()

        var pendingCompletion: String?
        var didEmitCompletion = false

        let completeWith: @Sendable (String?) -> Void = { result in
            if !didEmitCompletion {
                didEmitCompletion = true
                DispatchQueue.main.async { onComplete(result) }
            }
        }

        outputPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }

            lock.lock()
            jsonBuffer.append(data)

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
                    onOutput: { chunk in DispatchQueue.main.async { onOutput(chunk) } },
                    onThinking: { t in DispatchQueue.main.async { onThinking?(t) } },
                    onToolUse: { tu in DispatchQueue.main.async { onToolUse?(tu) } },
                    onTerminalOutput: { o in DispatchQueue.main.async { onTerminalOutput?(o) } },
                    onUsage: { u in DispatchQueue.main.async { onUsage?(u) } },
                    onResult: { result in pendingCompletion = result }
                )
            }
            lock.unlock()
        }

        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let text = String(data: data, encoding: .utf8), !text.isEmpty {
                NSLog("claude stderr: %@", text)
                DispatchQueue.main.async { onTerminalOutput?(text) }
            }
        }

        process.terminationHandler = { [weak self] terminated in
            self?.currentRun = nil
            self?.isSending = false
            outputPipe.fileHandleForReading.readabilityHandler = nil
            errorPipe.fileHandleForReading.readabilityHandler  = nil

            if terminated.terminationReason == .uncaughtSignal || terminated.terminationStatus != 0 {
                if !didEmitCompletion { completeWith(pendingCompletion) }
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

        // Write the prompt to stdin and close to signal EOF.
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
        onUsage: ((RunUsage) -> Void)?,
        onResult: @escaping (String?) -> Void
    ) {
        guard let type = json["type"] as? String else { return }

        switch type {
        case "system":
            if claudeSessionId == nil, let sid = json["session_id"] as? String {
                claudeSessionId = sid
            }

        case "assistant":
            guard let message = json["message"] as? [String: Any],
                  let content = message["content"] as? [[String: Any]] else { return }
            for block in content {
                guard let blockType = block["type"] as? String else { continue }
                switch blockType {
                case "text":
                    if let text = block["text"] as? String, !text.isEmpty { onOutput(text) }
                case "thinking":
                    if let t = block["thinking"] as? String, !t.isEmpty { onThinking?(t) }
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
                default: break
                }
            }

        case "tool_result":
            guard let id = json["tool_use_id"] as? String,
                  var toolUse = pendingToolUses[id] else { return }
            let isError = json["is_error"] as? Bool ?? false
            let output  = extractText(from: json["content"])
            toolUse.result = output
            toolUse.status = isError ? .error : .success
            pendingToolUses[id] = toolUse
            onToolUse?(toolUse)
            onTerminalOutput?(output)

        case "user":
            // Some CLI versions emit tool results inside user-type events
            // as content blocks with type "tool_result".  Extract and
            // process each one so denied tools are surfaced correctly.
            guard let message = json["message"] as? [String: Any],
                  let content = message["content"] as? [[String: Any]] else { return }
            for block in content {
                guard let blockType = block["type"] as? String,
                      blockType == "tool_result",
                      let id = block["tool_use_id"] as? String,
                      var toolUse = pendingToolUses[id] else { continue }
                let isError = block["is_error"] as? Bool ?? false
                let output  = extractText(from: block["content"])
                toolUse.result = output
                toolUse.status = isError ? .error : .success
                pendingToolUses[id] = toolUse
                onToolUse?(toolUse)
                onTerminalOutput?(output)
            }

        case "result":
            let result = json["result"] as? String
            onResult(result)
            // Extract authoritative token usage when present.
            if let usageDict = json["usage"] as? [String: Any],
               let input  = usageDict["input_tokens"]  as? Int,
               let output = usageDict["output_tokens"] as? Int {
                onUsage?(RunUsage(inputTokens: input, outputTokens: output))
            }

        default: break
        }
    }

    // MARK: - Helpers

    private func stringify(_ value: Any?) -> String {
        guard let value else { return "" }
        if let s = value as? String { return s }
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return String(describing: value)
        }
        return text
    }

    private func extractText(from content: Any?) -> String {
        if let s = content as? String { return s }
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
    static func findClaudeExecutable(override: String? = nil) -> String {
        let fm = FileManager.default

        if let override, fm.isExecutableFile(atPath: override) { return override }

        let candidates = [
            "\(NSHomeDirectory())/.local/bin/claude",
            "/usr/local/bin/claude",
            "/opt/homebrew/bin/claude",
            "\(NSHomeDirectory())/bin/claude",
            "\(NSHomeDirectory())/.claude/local/claude",
        ]

        for c in candidates where fm.isExecutableFile(atPath: c) { return c }

        // Fall back to `which claude`.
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
        } catch {}

        return "\(NSHomeDirectory())/.local/bin/claude"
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
        case .notImplemented:        return "This feature is not yet implemented"
        case .sessionNotFound:       return "Claude Code session not found"
        case .communicationFailed:   return "Failed to communicate with Claude Code CLI"
        case .claudeNotFound:        return "Claude CLI executable not found"
        case .alreadySending:        return "A message is already being sent"
        case .processTerminated:     return "Claude Code process terminated unexpectedly"
        }
    }
}
