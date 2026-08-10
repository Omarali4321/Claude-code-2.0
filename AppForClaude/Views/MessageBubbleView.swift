//
//  MessageBubbleView.swift
//  AppForClaude
//
//  Created on 2026-08-11.
//

import SwiftUI

/// A single chat message rendered as a Messages-style bubble: the user's
/// messages are right-aligned blue bubbles, Claude's are left-aligned with an
/// icon. Attachments render as small chips inside user bubbles.
struct MessageBubbleView: View {
    let message: Message
    var onDelete: (() -> Void)? = nil

    @State private var showDeleteConfirmation = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if message.isUser {
                Spacer(minLength: 48)
                userBubble
            } else {
                claudeIcon
                claudeBubble
                Spacer(minLength: 48)
            }
        }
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

    // MARK: - Claude (left)

    private var claudeIcon: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(
                LinearGradient(
                    colors: [.purple, .blue],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(Circle())
            .shadow(color: .purple.opacity(0.25), radius: 3, y: 1)
            .padding(.bottom, 2)
            .accessibilityHidden(true)
    }

    private var claudeBubble: some View {
        VStack(alignment: .leading, spacing: 4) {
            MessageContentView(message: message)
                .textSelection(.enabled)

            Text(message.timestamp, style: .time)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.secondary.opacity(0.15), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
        .frame(maxWidth: 560, alignment: .leading)
    }

    // MARK: - User (right, blue)

    private var userBubble: some View {
        VStack(alignment: .trailing, spacing: 4) {
            VStack(alignment: .trailing, spacing: 6) {
                Text(message.content)
                    .textSelection(.enabled)
                    .foregroundStyle(.white)

                if !message.attachments.isEmpty {
                    ForEach(message.attachments, id: \.self) { path in
                        attachmentChip(path)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.blue)
            )
            .shadow(color: .black.opacity(0.12), radius: 5, y: 2)

            Text(message.timestamp, style: .time)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 560, alignment: .trailing)
    }

    private func attachmentChip(_ path: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "doc")
                .font(.caption)
            Text(URL(fileURLWithPath: path).lastPathComponent)
                .font(.caption)
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.18))
        .clipShape(Capsule())
        .help(path)
    }

    // MARK: - Helpers

    private func copyMessageText() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(message.content, forType: .string)
    }
}
