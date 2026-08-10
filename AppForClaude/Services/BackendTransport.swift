//
//  BackendTransport.swift
//  AppForClaude
//
//  Headroom-ready protocol abstraction over the Claude backend.  Today
//  the only concrete implementation is `ClaudeCodeService` which drives
//  the `claude` CLI over stdio.  A future implementation could use the
//  Messages API over HTTP, a WebSocket stream, or any other transport
//  without touching the ViewModel or higher layers.
//
//  ClaudeClient sits one layer above: it wraps a BackendTransport and
//  handles prompt assembly (attachment embedding, session resume).
//

import Foundation

// MARK: - RunUsage

/// Token usage reported by the backend after a turn completes.
struct RunUsage {
    var inputTokens: Int
    var outputTokens: Int
}

// MARK: - BackendTransport

protocol BackendTransport: AnyObject {

    /// Prepare a session for future messages.
    ///
    /// - Parameters:
    ///   - projectPath: Working directory for the Claude Code session.
    ///   - sessionId:   App-level identifier for this session.
    ///   - resumeSessionId: Real Claude Code session id from a prior run, or
    ///     `nil` to start a fresh conversation.
    func startSession(
        projectPath: String,
        sessionId: UUID,
        resumeSessionId: String?
    ) async throws

    /// Send a single message through the backend and stream the response.
    ///
    /// The backend invokes callbacks on the **main queue** as events arrive:
    /// - `onOutput`      — assistant text chunk
    /// - `onThinking`    — extended thinking block
    /// - `onToolUse`     — tool invocation (start / update / complete)
    /// - `onTerminalOutput` — raw tool output or stderr for the terminal panel
    /// - `onUsage`       — token usage from the result event (optional)
    /// - `onComplete`    — final text (may be `nil`) after the turn ends
    func sendMessage(
        _ message: String,
        sessionId: UUID,
        onOutput: @escaping @Sendable (String) -> Void,
        onThinking: (@Sendable (String) -> Void)?,
        onToolUse: (@Sendable (ToolUse) -> Void)?,
        onTerminalOutput: (@Sendable (String) -> Void)?,
        onUsage: (@Sendable (RunUsage) -> Void)?,
        onComplete: @escaping @Sendable (String?) -> Void
    ) async throws

    /// Stop (and remove) a running session.
    func stopSession(sessionId: UUID) async throws

    /// Terminate the running Claude process without removing the session
    /// record (used by the Stop button).
    func terminateProcess(for sessionId: UUID)

    /// The real Claude Code session id captured from the first run, if any.
    func claudeSessionId(for sessionId: UUID) -> String?
}

// MARK: - ClaudeClient

/// High-level conversation client.  Knows how to assemble a prompt
/// (embed attachments), start/resume a session, and delegate streaming
/// to a `BackendTransport`.  `ContentViewModel` depends on this protocol,
/// never on the concrete transport.
protocol ClaudeClient: AnyObject {

    /// Prepare a session for future messages.
    func startSession(
        projectPath: String,
        sessionId: UUID,
        resumeSessionId: String?
    ) async throws

    /// Send a user message with optional file attachments.
    ///
    /// Implementations embed file contents into the prompt when feasible
    /// and call `transport.sendMessage` behind the scenes.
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
    ) async throws

    /// Discard the in-progress response and terminate the backend process.
    func stop(sessionId: UUID) async

    /// The real Claude Code session id, if known.
    func claudeSessionId(for sessionId: UUID) -> String?
}
