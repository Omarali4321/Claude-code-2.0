//
//  ConversationView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

struct ConversationView: View {
    let session: Session
    @ObservedObject var viewModel: ContentViewModel
    @State private var messageText = ""
    @State private var showTerminal = false
    @FocusState private var isInputFocused: Bool
    @State private var showRenameSheet = false
    @State private var showDeleteConfirmation = false
    @State private var newSessionName = ""
    @AppStorage("terminalVisible") private var terminalVisibleDefault = true

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.name)
                        .font(.headline)
                    if let project = viewModel.project(for: session) {
                        Text(project.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                // Stop button appears only while a response is streaming.
                if viewModel.isStreaming(in: session) {
                    Button(action: { viewModel.stopClaudeGeneration(for: session) }) {
                        Label("Stop", systemImage: "stop.fill")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.red)
                    .help("Stop generating")
                    .transition(.opacity)
                }

                Button(action: { newSessionName = session.name; showRenameSheet = true }) {
                    Label("Rename", systemImage: "pencil")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Rename session")

                Button(action: { showDeleteConfirmation = true }) {
                    Label("Delete", systemImage: "trash")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)
                .help("Delete session")

                Button(action: exportConversation) {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Export conversation to Markdown")

                Button(action: { showTerminal.toggle() }) {
                    Label("Terminal", systemImage: "terminal")
                }
                .buttonStyle(.borderless)
            }
            .padding()
            .background(.ultraThinMaterial)

            Divider()

            // Messages
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {

                        ForEach(viewModel.messages(for: session)) { message in
                            MessageRow(message: message, onDelete: {
                                viewModel.deleteMessage(message, in: session)
                            })
                            .id(message.id)
                        }

                        // Animated typing dots while waiting for the first chunk.
                        if viewModel.isWaitingForResponse(in: session) {
                            TypingIndicatorView()
                                .id("typing-indicator")
                        }

                        if viewModel.messages(for: session).isEmpty &&
                            !viewModel.isWaitingForResponse(in: session) {
                            VStack(spacing: 12) {
                                Image(systemName: "bubble.left.and.text.bubble.right")
                                    .font(.system(size: 48))
                                    .foregroundStyle(.secondary)

                                Text("No messages yet")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)

                                Text("Start a conversation with Claude")
                                    .font(.callout)
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.top, 100)
                        }
                    }
                    .padding()
                }
                .onChange(of: viewModel.messages(for: session).count) {
                    scrollToBottom(proxy)
                }
                .onChange(of: viewModel.messages(for: session).last?.content) {
                    scrollToBottom(proxy)
                }
                .onAppear {
                    scrollToBottom(proxy)
                }
                .accessibilityLabel("Conversation")
            }

            Divider()

            // Terminal panel (if visible)
            if showTerminal {
                TerminalView(sessionId: session.id, viewModel: viewModel)
                    .frame(minHeight: 150, idealHeight: 200, maxHeight: 400)

                Divider()
            }

            // Error banner (if the last send failed)
            if let error = viewModel.errorBySession[session.id] {
                ErrorMessageView(
                    message: error,
                    onRetry: { viewModel.retryLastMessage(in: session) },
                    onDismiss: { viewModel.dismissError(for: session) }
                )
                .padding(.vertical, 6)
            }

            // Input area
            MessageInputView(
                messageText: $messageText,
                onSend: {
                    viewModel.sendMessage(messageText, in: session)
                    messageText = ""
                }
            )
            .focused($isInputFocused)
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleTerminal)) { _ in
            withAnimation {
                showTerminal.toggle()
                if showTerminal {
                    viewModel.startPTY(for: session)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusInput)) { _ in
            isInputFocused = true
        }
        .onAppear {
            // Apply the persisted default for terminal visibility.
            showTerminal = terminalVisibleDefault

            // Start the interactive terminal if visible.
            if showTerminal {
                viewModel.startPTY(for: session)
            }
        }
        .sheet(isPresented: $showRenameSheet) {
            VStack(spacing: 16) {
                Text("Rename Session")
                    .font(.headline)

                TextField("Session name", text: $newSessionName)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Cancel") {
                        showRenameSheet = false
                    }
                    .keyboardShortcut(.cancelAction)

                    Button("Rename") {
                        var updated = session
                        updated.name = newSessionName
                        viewModel.updateSession(updated)
                        showRenameSheet = false
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(newSessionName.isEmpty)
                }
            }
            .padding()
            .frame(width: 300)
        }
        .confirmationDialog("Delete Session", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                viewModel.deleteSession(session)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to delete this session? All messages will be lost.")
        }
    }

    // MARK: - Scroll helpers

    /// Scrolls to the newest message, or to the typing indicator while the
    /// first chunk is still pending.
    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        let messages = viewModel.messages(for: session)

        if viewModel.isWaitingForResponse(in: session) {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo("typing-indicator", anchor: .bottom)
            }
        } else if let last = messages.last {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    private func exportConversation() {
        let messages = viewModel.messagesBySession[session.id] ?? []
        guard !messages.isEmpty else { return }
        _ = MarkdownExporter.export(messages, sessionName: session.name)
    }
}

struct MessageRow: View {
    let message: Message
    var onDelete: (() -> Void)? = nil

    @State private var showDeleteConfirmation = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: message.isUser ? "person.circle.fill" : "sparkles.square.filled.on.square")
                .font(.title2)
                .foregroundStyle(message.isUser ? .blue : .purple)

            VStack(alignment: .leading, spacing: 8) {
                Text(message.isUser ? "You" : "Claude")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                if message.isUser {
                    Text(message.content)
                        .textSelection(.enabled)
                } else {
                    MessageContentView(message: message)
                }

                Text(message.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 40)
        }
        .padding(.horizontal)
        .contextMenu {
            Button("Copy Message Text") {
                copyMessageText()
            }
            if onDelete != nil {
                Divider()
                Button("Delete Message", role: .destructive) {
                    showDeleteConfirmation = true
                }
            }
        }
        .confirmationDialog("Delete Message", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                onDelete?()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Delete this message from the conversation?")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(message.isUser ? "Message from you" : "Message from Claude")
    }

    private func copyMessageText() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(message.content, forType: .string)
    }
}
