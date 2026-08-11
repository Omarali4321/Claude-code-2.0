//
//  ContextInspectorView.swift
//  AppForClaude
//
//  Displays context usage stats for the current session: token budget,
//  message count, character count, and a per-message breakdown.  Uses
//  `ContextProcessor` for token estimation (the backend may report
//  authoritative numbers on the final message).
//

import SwiftUI

struct ContextInspectorView: View {
    let messages: [Message]
    let session: Session
    var contextProcessor: ContextProcessor = DefaultContextProcessor()

    private var usage: ContextUsage {
        contextProcessor.usage(for: messages)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Label("Context", systemImage: "text.badge.checkmark")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Token budget card
                    tokenCard

                    Divider()

                    // Message stats
                    statsSection

                    Divider()

                    // Per-message breakdown
                    messageBreakdown
                }
                .padding(10)
            }
        }
    }

    // MARK: - Token budget

    private var tokenCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Token Budget")
                .font(.caption)
                .fontWeight(.semibold)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Input")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(compactCount(usage.inputTokens))
                        .font(.title3)
                        .fontWeight(.medium)
                        .monospacedDigit()
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Output")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(compactCount(usage.outputTokens))
                        .font(.title3)
                        .fontWeight(.medium)
                        .monospacedDigit()
                }
            }

            // Visual bar
            GeometryReader { geo in
                let total = usage.inputTokens + usage.outputTokens
                let inputFrac = total > 0 ? CGFloat(usage.inputTokens) / CGFloat(total) : 0.5
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.secondary.opacity(0.12))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.blue)
                        .frame(width: geo.size.width * inputFrac)
                }
            }
            .frame(height: 6)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 0.5)
        )
    }

    // MARK: - Stats

    private var statsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Session Stats")
                .font(.caption)
                .fontWeight(.semibold)

            statRow("Messages", value: "\(usage.messageCount)")
            statRow("Characters", value: compactCount(usage.characters))
            statRow("Est. Input Tokens", value: compactCount(usage.inputTokens))
            statRow("Est. Output Tokens", value: compactCount(usage.outputTokens))

            if let lastAssistant = messages.last(where: { !$0.isUser }),
               let duration = lastAssistant.completionDuration {
                statRow("Last Reply Duration", value: String(format: "%.1fs", duration))
            }
        }
    }

    private func statRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption)
                .monospacedDigit()
        }
    }

    // MARK: - Per-message breakdown

    private var messageBreakdown: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Message Breakdown")
                .font(.caption)
                .fontWeight(.semibold)

            if messages.isEmpty {
                Text("No messages yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(messages) { msg in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(msg.isUser ? Color.blue : Color.purple)
                            .frame(width: 6, height: 6)

                        Text(msg.isUser ? "You" : "Claude")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .leading)

                        Spacer(minLength: 0)

                        Text("\(contextProcessor.estimatedTokens(for: msg.content)) tok")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)

                        Text("\(msg.content.count) ch")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func compactCount(_ count: Int) -> String {
        count >= 1000 ? String(format: "%.1fk", Double(count) / 1000.0) : "\(count)"
    }
}
