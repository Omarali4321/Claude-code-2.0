//
//  MessageInputView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

struct MessageInputView: View {
    @Binding var messageText: String
    let onSend: (String, [URL]) -> Void
    /// Externally-provided files (e.g. from the file browser inspector).
    /// Merged into local `attachments` when non-empty, then cleared.
    @Binding var pendingAttachments: [URL]

    @State private var attachments: [URL] = []
    @FocusState private var isInputFocused: Bool

    private var trimmedText: String {
        messageText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        !trimmedText.isEmpty || !attachments.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            // Attached file chips
            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(attachments, id: \.self) { url in
                            AttachmentChip(url: url) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    attachments.removeAll { $0 == url }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
            }

            HStack(alignment: .bottom, spacing: 12) {
                // Attach files button
                Button {
                    Task {
                        let picked = await FilePicker.pickFiles()
                        guard !picked.isEmpty else { return }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            for url in picked where !attachments.contains(url) {
                                attachments.append(url)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "paperclip")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(attachments.isEmpty ? Color.secondary : Color.blue)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("Attach files")
                .accessibilityLabel("Attach files")

                TextField("Message Claude...", text: $messageText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...10)
                    .focused($isInputFocused)
                    .accessibilityLabel("Message Claude")
                    .accessibilityHint("Type a message and press Return to send")
                    .onSubmit {
                        if canSend {
                            send()
                        }
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .foregroundStyle(canSend ? Color.blue : Color.secondary)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .keyboardShortcut(.return, modifiers: .command)
                .accessibilityLabel("Send message")
                .help("Send message (Cmd+Return)")
            }
            .padding()
            .background(.ultraThinMaterial)
        }
        .onAppear {
            isInputFocused = true
        }
        .onChange(of: pendingAttachments) {
            guard !pendingAttachments.isEmpty else { return }
            for url in pendingAttachments where !attachments.contains(url) {
                attachments.append(url)
            }
            pendingAttachments = []
        }
    }

    private func send() {
        let text = trimmedText
        onSend(text, attachments)
        messageText = ""
        attachments = []
    }
}

/// A small removable chip representing one attached file.
struct AttachmentChip: View {
    let url: URL
    let onRemove: () -> Void

    private var displayName: String {
        let last = url.lastPathComponent
        return last.isEmpty ? url.path : last
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "doc")
                .font(.caption)
            Text(displayName)
                .font(.caption)
                .lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(displayName)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.blue.opacity(0.1))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.blue.opacity(0.25), lineWidth: 1))
        .help(url.path)
    }
}
