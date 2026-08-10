//
//  ClaudeCodeClient.swift
//  AppForClaude
//
//  Default `ClaudeClient` implementation.  Wraps a `BackendTransport`
//  (typically `ClaudeCodeService`) and adds prompt assembly — embedding
//  file attachments, building the final prompt string, and delegating
//  session start / resume to the transport.
//
//  ContentViewModel depends on the `ClaudeClient` protocol, so a
//  different transport (e.g. an HTTP-based API client) can be swapped
//  in without touching the ViewModel.
//

import Foundation

final class ClaudeCodeClient: ClaudeClient {

    private let transport: BackendTransport

    init(transport: BackendTransport = ClaudeCodeService()) {
        self.transport = transport
    }

    // MARK: - ClaudeClient

    func startSession(
        projectPath: String,
        sessionId: UUID,
        resumeSessionId: String?
    ) async throws {
        try await transport.startSession(
            projectPath: projectPath,
            sessionId: sessionId,
            resumeSessionId: resumeSessionId
        )
    }

    func send(
        _ content: String,
        attachments: [URL],
        projectPath: String,
        session: Session,
        onOutput: @escaping @Sendable (String) -> Void,
        onThinking: (@Sendable (String) -> Void)?,
        onToolUse: (@Sendable (ToolUse) -> Void)?,
        onTerminalOutput: (@Sendable (String) -> Void)?,
        onUsage: (@Sendable (RunUsage) -> Void)?,
        onComplete: @escaping @Sendable (String?) -> Void
    ) async throws {
        let prompt = Self.buildPrompt(content: content, attachments: attachments)

        try await transport.startSession(
            projectPath: projectPath,
            sessionId: session.id,
            resumeSessionId: session.claudeSessionId
        )

        try await transport.sendMessage(
            prompt,
            sessionId: session.id,
            onOutput: onOutput,
            onThinking: onThinking,
            onToolUse: onToolUse,
            onTerminalOutput: onTerminalOutput,
            onUsage: onUsage,
            onComplete: onComplete
        )
    }

    func stop(sessionId: UUID) async {
        try? await transport.stopSession(sessionId: sessionId)
    }

    func claudeSessionId(for sessionId: UUID) -> String? {
        transport.claudeSessionId(for: sessionId)
    }

    // MARK: - Prompt Assembly

    /// Builds the prompt sent to Claude Code.  Attached files whose
    /// contents fit the embed budget are inlined as fenced code blocks;
    /// anything else is included as a path-only reference.
    static func buildPrompt(content: String, attachments: [URL]) -> String {
        guard !attachments.isEmpty else { return content }

        var sections: [String] = []
        for url in attachments {
            if let text = FilePicker.contents(for: url) {
                let language = languageHint(for: url)
                sections.append("""
                [Attached file: \(url.path)]
                ```\(language)
                \(text)
                ```
                """)
            } else {
                sections.append("[Attached file: \(url.path)] (content not embedded — too large or not readable text)")
            }
        }
        sections.append(content)
        return sections.joined(separator: "\n\n")
    }

    /// Maps a file extension to a fence language for embedded attachments.
    static func languageHint(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "swift": return "swift"
        case "py":    return "python"
        case "js", "mjs", "cjs": return "javascript"
        case "ts":    return "typescript"
        case "jsx":   return "jsx"
        case "tsx":   return "tsx"
        case "json":  return "json"
        case "yml", "yaml": return "yaml"
        case "md", "markdown": return "markdown"
        case "sh", "bash", "zsh": return "bash"
        case "html":  return "html"
        case "css":   return "css"
        case "sql":   return "sql"
        case "go":    return "go"
        case "rs":    return "rust"
        case "rb":    return "ruby"
        case "java":  return "java"
        case "c", "h": return "c"
        case "cpp", "cc", "hpp": return "cpp"
        case "txt", "text": return "text"
        default:      return ""
        }
    }
}
