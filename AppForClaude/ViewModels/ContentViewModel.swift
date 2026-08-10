//
//  ContentViewModel.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation
import SwiftUI
import UserNotifications

class ContentViewModel: ObservableObject {
    @Published var projects: [Project] = []
    @Published var sessions: [Session] = []
    @Published var selectedSidebarItem: SidebarItem?

    var messagesBySession: [UUID: [Message]] = [:]
    private var streamingMessagesBySession: [UUID: Message] = [:]

    /// Plain-text rendering of each session's terminal screen. NOT `@Published`:
    /// terminal refreshes are coalesced in `scheduleTerminalFlush()` (~30 fps),
    /// so publishing happens once per batch instead of on every chunk.
    var terminalOutputBySession: [UUID: String] = [:]

    /// Per-session ANSI screen emulators backing the terminal panel.
    private var terminalScreens: [UUID: TerminalScreen] = [:]

    /// Cached attributed renderings so repeated body evaluations don't re-run
    /// `renderAttributedString()` while the screen is unchanged.
    private var terminalRenderCache: [UUID: NSAttributedString] = [:]

    /// Coalescing for terminal refreshes: sessions marked dirty since the last
    /// flush trigger one `objectWillChange.send()`.
    private var dirtyTerminalSessions: Set<UUID> = []
    private var terminalFlushTimer: DispatchSourceTimer?
    private var terminalFlushPending = false
    private let terminalRefreshInterval: TimeInterval = 1.0 / 30.0

    /// Last send failure per session, shown in an inline error banner with a
    /// Retry action that re-sends the failed message.
    @Published var errorBySession: [UUID: String] = [:]
    private var lastUserMessageBySession: [UUID: String] = [:]
    private var lastUserAttachmentsBySession: [UUID: [URL]] = [:]

    /// Active PTY sessions, keyed by app session UUID.
    private var ptySessions: [UUID: PTYService] = [:]

    private let projectService: ProjectService
    private let sessionService: SessionService
    private let claudeCodeService = ClaudeCodeService()
    private let persistenceService = PersistenceService()

    init() {
        // Initialize services with persistence
        projectService = ProjectService(persistenceService: persistenceService)
        sessionService = SessionService(persistenceService: persistenceService)

        loadProjects()
        loadSessions()
    }

    // MARK: - Projects

    func loadProjects() {
        projects = projectService.getAllProjects()
    }

    func addProject() {
        Task {
            let defaultDir: URL? = {
                let raw = UserDefaults.standard.string(forKey: "defaultProjectDirectory") ?? ""
                return raw.isEmpty ? nil : URL(fileURLWithPath: raw)
            }()
            guard let url = await DirectoryPicker.pickDirectory(defaultDirectory: defaultDir) else { return }
            let project = projectService.createProject(
                name: DirectoryPicker.projectName(from: url),
                path: url.path
            )
            projects.append(project)
        }
    }

    func deleteProject(_ project: Project) {
        // Delete all sessions for this project first
        let projectSessions = sessions.filter { $0.projectId == project.id }
        for session in projectSessions {
            deleteSession(session)
        }

        projectService.deleteProject(project)
        projects.removeAll { $0.id == project.id }
    }

    func updateProject(_ project: Project) {
        projectService.updateProject(project)
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        }
    }

    // MARK: - Sessions

    func loadSessions() {
        sessions = sessionService.getAllSessions()
    }

    func addSession(named name: String = "New Session", project: Project? = nil) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = sessionService.createSession(
            name: trimmed.isEmpty ? "New Session" : trimmed,
            project: project
        )
        sessions.append(session)
        selectedSidebarItem = .session(session)
    }

    func startSession(for project: Project) {
        let session = sessionService.createSession(
            name: "Session - \(project.name)",
            project: project
        )
        sessions.append(session)
        selectedSidebarItem = .session(session)

        // Start Claude Code session in background
        Task {
            do {
                try await claudeCodeService.startSession(
                    projectPath: project.path,
                    sessionId: session.id
                )
            } catch {
                print("Failed to start Claude Code session: \(error)")
            }
        }
    }

    func deleteSession(_ session: Session) {
        sessionService.deleteSession(session)
        sessions.removeAll { $0.id == session.id }
        messagesBySession.removeValue(forKey: session.id)
        streamingMessagesBySession.removeValue(forKey: session.id)
        terminalOutputBySession.removeValue(forKey: session.id)
        terminalScreens.removeValue(forKey: session.id)
        terminalRenderCache.removeValue(forKey: session.id)
        dirtyTerminalSessions.remove(session.id)
        errorBySession.removeValue(forKey: session.id)
        lastUserMessageBySession.removeValue(forKey: session.id)

        if case .session(let selectedSession) = selectedSidebarItem,
           selectedSession.id == session.id {
            selectedSidebarItem = nil
        }
    }

    func updateSession(_ session: Session) {
        sessionService.updateSession(session)
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
        }
    }

    /// Resolves the project for a session (stored by ID) from the loaded projects.
    func project(for session: Session) -> Project? {
        guard let projectId = session.projectId else { return nil }
        return projects.first { $0.id == projectId }
    }

    // MARK: - Messages

    func messages(for session: Session) -> [Message] {
        var messages = messagesBySession[session.id] ?? []

        // Include streaming message if present
        if let streamingMessage = streamingMessagesBySession[session.id] {
            messages.append(streamingMessage)
        }

        return messages
    }

    /// True while Claude Code is producing a response for this session.
    func isStreaming(in session: Session) -> Bool {
        streamingMessagesBySession[session.id] != nil
    }

    /// True while streaming but no text has arrived yet (first-chunk wait).
    func isWaitingForResponse(in session: Session) -> Bool {
        guard let streaming = streamingMessagesBySession[session.id] else { return false }
        return streaming.content.isEmpty
    }

    // MARK: - Error handling

    /// Dismisses the inline error banner for a session.
    func dismissError(for session: Session) {
        errorBySession.removeValue(forKey: session.id)
    }

    /// Re-sends the last user message that failed to send.
    func retryLastMessage(in session: Session) {
        guard let content = lastUserMessageBySession[session.id], !content.isEmpty else {
            return
        }
        dismissError(for: session)
        let attachments = lastUserAttachmentsBySession[session.id] ?? []
        sendMessage(content, attachments: attachments, in: session)
    }

    func loadMessages(for session: Session) {
        let messages = persistenceService.loadMessages(forSession: session.id)
        messagesBySession[session.id] = messages
    }

    /// Removes a single message from a session and persists the change.
    func deleteMessage(_ message: Message, in session: Session) {
        var messages = messagesBySession[session.id] ?? []
        messages.removeAll { $0.id == message.id }
        messagesBySession[session.id] = messages
        saveMessages(for: session)
    }

    func sendMessage(_ content: String, attachments: [URL] = [], in session: Session) {
        // Build the actual prompt: embed attached file contents as fenced code
        // blocks so Claude can read them. Large/unreadable files become a
        // path-only reference.
        let prompt = Self.buildPrompt(content: content, attachments: attachments)

        let userMessage = Message(
            content: content,
            isUser: true,
            timestamp: Date(),
            attachments: attachments.map { $0.path }
        )

        var messages = messagesBySession[session.id] ?? []
        messages.append(userMessage)
        messagesBySession[session.id] = messages

        // Remember the message so Retry can re-send it after a failure.
        lastUserMessageBySession[session.id] = content
        lastUserAttachmentsBySession[session.id] = attachments
        errorBySession.removeValue(forKey: session.id)

        // Send to Claude Code CLI
        Task { @MainActor in
            do {
                // Create streaming assistant message
                let assistantMessage = Message(
                    content: "",
                    isUser: false,
                    timestamp: Date()
                )
                streamingMessagesBySession[session.id] = assistantMessage
                objectWillChange.send()

                // Ensure the Claude Code session is active, resuming the
                // persisted session id when this conversation was continued
                // from a previous app launch.
                let projectPath = self.project(for: session)?.path ?? ""
                try await claudeCodeService.startSession(
                    projectPath: projectPath,
                    sessionId: session.id,
                    resumeSessionId: session.claudeSessionId
                )

                // Send message and collect streaming response
                try await claudeCodeService.sendMessage(prompt, sessionId: session.id,
                    onOutput: { [weak self] output in
                        guard let self = self else { return }

                        // Update streaming message content
                        if var message = self.streamingMessagesBySession[session.id] {
                            message.content += output
                            self.streamingMessagesBySession[session.id] = message
                            self.objectWillChange.send()
                        }
                    },
                    onThinking: { [weak self] thinking in
                        guard let self = self else { return }

                        // Accumulate reasoning into the streaming message.
                        if var message = self.streamingMessagesBySession[session.id] {
                            message.thinkingContent = (message.thinkingContent ?? "") + thinking
                            self.streamingMessagesBySession[session.id] = message
                            self.objectWillChange.send()
                        }
                    },
                    onToolUse: { [weak self] toolUse in
                        guard let self = self else { return }

                        // Insert or update the tool use by its id.
                        if var message = self.streamingMessagesBySession[session.id] {
                            if let index = message.toolUses.firstIndex(where: { $0.id == toolUse.id }) {
                                message.toolUses[index] = toolUse
                            } else {
                                message.toolUses.append(toolUse)
                            }
                            self.streamingMessagesBySession[session.id] = message
                            self.objectWillChange.send()
                        }
                    },
                    onTerminalOutput: { [weak self] output in
                        guard let self = self else { return }

                        // Feed tool output / diagnostics through the ANSI screen.
                        self.processTerminalText(output + "\n", for: session.id)
                    },
                    onComplete: { [weak self] result in
                        guard let self = self else { return }

                        // Send a notification so the user knows a reply arrived,
                        // even when the app is not focused.
                        if !NSApp.isActive {
                            self.notify(title: "Claude",
                                        body: "Response received in \(session.name)")
                        }

                        // Persist the real Claude Code session id for --resume
                        // on future app launches.
                        if let claudeSessionId = self.claudeCodeService.claudeSessionId(for: session.id),
                           claudeSessionId != session.claudeSessionId {
                            var updatedSession = session
                            updatedSession.claudeSessionId = claudeSessionId
                            self.updateSession(updatedSession)
                        }

                        // Move streaming message to permanent messages
                        if let finalMessage = self.streamingMessagesBySession[session.id] {
                            var messages = self.messagesBySession[session.id] ?? []
                            messages.append(finalMessage)
                            self.messagesBySession[session.id] = messages
                            self.streamingMessagesBySession.removeValue(forKey: session.id)
                            self.objectWillChange.send()

                            // Persist messages
                            self.saveMessages(for: session)
                        }
                    }
                )

            } catch {
                // Surface the failure in an inline banner with a Retry button
                // instead of injecting a placeholder into the conversation.
                print("Claude Code error: \(error)")
                self.streamingMessagesBySession.removeValue(forKey: session.id)
                self.errorBySession[session.id] = error.localizedDescription
                self.objectWillChange.send()
            }
        }
    }

    // MARK: - Prompt Building

    /// Builds the prompt sent to Claude Code. Attached files whose contents fit
    /// the embed budget are inlined as fenced code blocks; anything else is
    /// included as a path-only reference so Claude still knows the file exists.
    static func buildPrompt(content: String, attachments: [URL]) -> String {
        guard !attachments.isEmpty else { return content }

        var sections: [String] = []
        for url in attachments {
            if let text = FilePicker.contents(for: url) {
                let language = Self.languageHint(for: url)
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
        case "py": return "python"
        case "js", "mjs", "cjs": return "javascript"
        case "ts": return "typescript"
        case "jsx": return "jsx"
        case "tsx": return "tsx"
        case "json": return "json"
        case "yml", "yaml": return "yaml"
        case "md", "markdown": return "markdown"
        case "sh", "bash", "zsh": return "bash"
        case "html": return "html"
        case "css": return "css"
        case "sql": return "sql"
        case "go": return "go"
        case "rs": return "rust"
        case "rb": return "ruby"
        case "java": return "java"
        case "c", "h": return "c"
        case "cpp", "cc", "hpp": return "cpp"
        case "txt", "text": return "text"
        default: return ""
        }
    }

    // MARK: - Persistence Helpers

    func saveMessages(for session: Session) {
        if let messages = messagesBySession[session.id] {
            persistenceService.saveMessages(messages, forSession: session.id)
        }
    }

    // MARK: - Stop / Cancel

    /// Terminate the Claude Code process for a session and discard the
    /// in-progress streaming message.
    func stopClaudeGeneration(for session: Session) {
        streamingMessagesBySession.removeValue(forKey: session.id)
        objectWillChange.send()
        Task { try? await claudeCodeService.stopSession(sessionId: session.id) }
    }

    // MARK: - Status Bar

    /// Number of sessions currently sending a message.
    var activeStreamingCount: Int { streamingMessagesBySession.count }

    /// True when any session is mid-stream.
    var isAnyStreaming: Bool { !streamingMessagesBySession.isEmpty }

    // MARK: - Notifications

    /// Post a macOS user notification when permitted.
    ///
    /// Authorization is requested lazily on the first notification that would
    /// be shown, so the system permission prompt appears at most once instead
    /// of re-asking on every response. Once granted or denied, the status is
    /// remembered and no further prompts appear.
    func notify(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                Self.postNotification(center: center, title: title, body: body)
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted {
                        Self.postNotification(center: center, title: title, body: body)
                    }
                }
            default:
                break // denied — never prompt again
            }
        }
    }

    private static func postNotification(
        center: UNUserNotificationCenter,
        title: String,
        body: String
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    // MARK: - PTY Management

    /// Start an interactive shell for a session's project directory.
    func startPTY(for session: Session) {
        guard ptySessions[session.id] == nil else { return }

        let pty = PTYService()
        let projectPath = project(for: session)?.path

        pty.onOutput = { [weak self] data in
            guard let self = self else { return }
            self.processTerminalData(data, for: session.id)
        }

        pty.onExit = { [weak self] _ in
            DispatchQueue.main.async {
                self?.objectWillChange.send()
            }
        }

        do {
            try pty.start(workingDirectory: projectPath)
            ptySessions[session.id] = pty
            objectWillChange.send()
        } catch {
            print("Failed to start PTY: \(error)")
            processTerminalText("\r\n⚠️ Failed to start terminal: \(error.localizedDescription)\r\n", for: session.id)
        }
    }

    /// Send input to the PTY for a session.
    func sendToPTY(_ text: String, in sessionId: UUID) {
        ptySessions[sessionId]?.writeInput(text)
    }

    /// Send SIGINT to the PTY for a session.
    func sendPTYInterrupt(for sessionId: UUID) {
        ptySessions[sessionId]?.sendInterrupt()
    }

    /// Check if PTY is running for a session.
    func isPTYRunning(in session: UUID) -> Bool {
        ptySessions[session]?.isRunning ?? false
    }

    /// Clear terminal output for a session.
    func clearTerminalOutput(for session: UUID) {
        terminalScreens[session]?.clearAll()
        terminalScreens[session] = TerminalScreen()
        terminalOutputBySession[session] = ""
        terminalRenderCache.removeValue(forKey: session)
        objectWillChange.send()
    }

    /// Restart the PTY for a session.
    func restartPTY(for session: UUID) {
        guard let existingSession = sessions.first(where: { $0.id == session }) else { return }
        ptySessions[session]?.close()
        ptySessions.removeValue(forKey: session)
        clearTerminalOutput(for: session)
        startPTY(for: existingSession)
    }

    /// Terminate and clean up PTY for a session.
    func stopPTY(for session: UUID) {
        ptySessions[session]?.terminate()
        ptySessions[session]?.close()
        ptySessions.removeValue(forKey: session)
        terminalScreens.removeValue(forKey: session)
        terminalRenderCache.removeValue(forKey: session)
        terminalOutputBySession.removeValue(forKey: session)
    }

    /// Terminate all PTY sessions (called on app quit).
    func stopAllPTYs() {
        for (_, pty) in ptySessions {
            pty.terminate()
            pty.close()
        }
        ptySessions.removeAll()
        terminalScreens.removeAll()
        terminalRenderCache.removeAll()
        terminalOutputBySession.removeAll()
        dirtyTerminalSessions.removeAll()
    }

    // MARK: - ANSI Screen Helpers

    /// Attributed rendering of a session's terminal screen, cached until the
    /// underlying screen changes so idle body evaluations are cheap.
    func terminalAttributedString(for sessionId: UUID) -> NSAttributedString {
        if let cached = terminalRenderCache[sessionId] {
            return cached
        }
        let attributed = (terminalScreens[sessionId] ?? TerminalScreen()).renderAttributedString()
        terminalRenderCache[sessionId] = attributed
        return attributed
    }

    /// Feed raw PTY bytes through the session's screen emulator. Publishing is
    /// coalesced (~30 fps) so bursty shell output doesn't re-render the whole
    /// SwiftUI tree on every read.
    private func processTerminalData(_ data: Data, for sessionId: UUID) {
        let screen = terminalScreens[sessionId] ?? TerminalScreen()
        screen.process(data)
        terminalScreens[sessionId] = screen

        // Skip redundant publishes when the visible text didn't change.
        let newPlain = screen.renderPlain()
        guard newPlain != terminalOutputBySession[sessionId] else { return }
        terminalOutputBySession[sessionId] = newPlain
        terminalRenderCache.removeValue(forKey: sessionId)

        dirtyTerminalSessions.insert(sessionId)
        scheduleTerminalFlush()
    }

    /// Feed a String through the session's screen emulator.
    private func processTerminalText(_ text: String, for sessionId: UUID) {
        processTerminalData(Data(text.utf8), for: sessionId)
    }

    /// Batch-drain dirty terminal sessions on the next timer tick, at most
    /// `terminalRefreshInterval` apart.
    private func scheduleTerminalFlush() {
        guard !terminalFlushPending else { return }
        terminalFlushPending = true

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(
            deadline: .now() + terminalRefreshInterval,
            leeway: .milliseconds(5)
        )
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.terminalFlushPending = false
            self.terminalFlushTimer = nil
            if !self.dirtyTerminalSessions.isEmpty {
                self.dirtyTerminalSessions.removeAll()
                self.objectWillChange.send()
            }
        }
        timer.resume()
        terminalFlushTimer = timer
    }
}
