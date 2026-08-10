//
//  ToolUseView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

/// Card showing a single Claude Code tool invocation (Bash, Read, Edit, …),
/// its input, and its result. Status is color-coded and animated: a spinner
/// while running, then the result fades/slides in with its success or error
/// color.
struct ToolUseView: View {
    let toolUse: ToolUse

    @State private var showInput = false
    @State private var showResult = false

    private var isRunning: Bool { toolUse.status == .running }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header: icon, name, status
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .foregroundStyle(statusColor)
                    .symbolRenderingMode(.hierarchical)

                Text(toolUse.name)
                    .font(.caption)
                    .fontWeight(.semibold)

                Spacer()

                if isRunning {
                    ProgressView()
                        .controlSize(.mini)
                        .accessibilityHidden(true)
                }

                statusBadge
            }

            // Input (collapsible)
            if !toolUse.input.isEmpty {
                Button {
                    withAnimation { showInput.toggle() }
                } label: {
                    Label(showInput ? "Hide input" : "Show input",
                          systemImage: showInput ? "chevron.down" : "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                if showInput {
                    Text(toolUse.input)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.secondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            // Result (collapsible, animates in on completion)
            if let result = toolUse.result, !result.isEmpty {
                Button {
                    withAnimation { showResult.toggle() }
                } label: {
                    Label(showResult ? "Hide output" : "Show output",
                          systemImage: showResult ? "chevron.down" : "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                if showResult {
                    Text(result)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(statusColor.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isRunning
                      ? statusColor.opacity(0.08)
                      : Color(nsColor: .quaternarySystemFill).opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(statusColor.opacity(isRunning ? 0.35 : 0.18), lineWidth: 1)
        )
        .shadow(color: statusColor.opacity(isRunning ? 0.15 : 0), radius: 6, y: 1)
        .animation(.easeInOut(duration: 0.25), value: toolUse.status)
        .contextMenu {
            if !toolUse.input.isEmpty {
                Button("Copy Input") {
                    copyToPasteboard(toolUse.input)
                }
            }
            if let result = toolUse.result, !result.isEmpty {
                Button("Copy Output") {
                    copyToPasteboard(result)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(toolUse.name) tool \(statusLabel.lowercased())")
    }

    private func copyToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private var statusColor: Color {
        switch toolUse.status {
        case .running: return .blue
        case .success: return .green
        case .error: return .red
        }
    }

    private var iconName: String {
        switch toolUse.name {
        case "Bash": return "terminal"
        case "Read": return "doc.text"
        case "Edit": return "pencil"
        case "Write": return "square.and.pencil"
        case "Glob", "Grep": return "magnifyingglass"
        case "WebFetch", "WebSearch": return "globe"
        default: return "wrench.and.screwdriver"
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        Text(statusLabel)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(statusColor.opacity(0.15))
            .foregroundStyle(statusColor)
            .clipShape(Capsule())
    }

    private var statusLabel: String {
        switch toolUse.status {
        case .running: return "Running"
        case .success: return "Success"
        case .error: return "Error"
        }
    }
}

#Preview {
    VStack(spacing: 12) {
        ToolUseView(toolUse: ToolUse(id: "1", name: "Bash", input: "ls -la", result: "total 0\ndrwxr-xr-x  2 user staff 64 Aug 10 21:00 .", status: .success))
        ToolUseView(toolUse: ToolUse(id: "2", name: "Bash", input: "cat missing.txt", result: "cat: missing.txt: No such file or directory", status: .error))
        ToolUseView(toolUse: ToolUse(id: "3", name: "Bash", input: "git status", result: nil, status: .running))
    }
    .padding()
    .frame(width: 400)
}
