//
//  DiffView.swift
//  AppForClaude
//
//  Inline diff renderer presented as a sheet.  Each hunk is shown with
//  its `@@` header and color-coded lines: green for additions, red for
//  deletions, monospaced with a line-number gutter.
//

import SwiftUI
import AppKit

struct DiffView: View {
    let diff: GitDiff

    /// Optional callback to toggle staging from the diff view.
    var onToggleStaged: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Label(diff.path, systemImage: "doc.text.magnifyingglass")
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer()

                if let onToggleStaged {
                    Button(action: onToggleStaged) {
                        Label("Toggle Staged", systemImage: "arrow.left.arrow.right.circle")
                    }
                    .controlSize(.small)
                }

                Button(action: { dismiss() }) {
                    Label("Close", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .help("Close diff")
            }
            .padding()
            .background(.ultraThinMaterial)

            Divider()

            // Body
            if diff.hunks.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 32))
                        .foregroundStyle(.green)
                    Text("No changes for this file.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(diff.hunks) { hunk in
                            hunkView(hunk)
                        }
                    }
                    .padding(12)
                    .font(.system(.callout, design: .monospaced))
                }
                .background(Color(nsColor: .textBackgroundColor))
            }
        }
        .frame(minWidth: 520, minHeight: 400)
        .textSelection(.enabled)
    }

    // MARK: - Hunk rendering

    private func hunkView(_ hunk: GitDiffHunk) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Hunk header
            Text(hunk.header)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.blue.opacity(0.12))
                .frame(maxWidth: .infinity, alignment: .leading)

            ForEach(hunk.lines) { line in
                diffLine(line)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 0.5)
        )
        .padding(.bottom, 10)
    }

    private func diffLine(_ line: GitDiffLine) -> some View {
        HStack(alignment: .top, spacing: 0) {
            // Sign gutter
            Text(sign(for: line))
                .frame(width: 14, alignment: .center)
                .foregroundStyle(signColor(for: line))

            // Line content
            Text(line.content.isEmpty ? " " : line.content)
                .foregroundStyle(contentColor(for: line))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(background(for: line))
    }

    // MARK: - Color helpers

    private func sign(for line: GitDiffLine) -> String {
        switch line.type {
        case .addition: return "+"
        case .deletion: return "-"
        case .context:  return " "
        case .header:   return " "
        }
    }

    private func signColor(for line: GitDiffLine) -> Color {
        switch line.type {
        case .addition: return .green
        case .deletion: return .red
        case .context:  return .clear
        case .header:   return .secondary
        }
    }

    private func contentColor(for line: GitDiffLine) -> Color {
        switch line.type {
        case .addition: return Color(nsColor: .textColor)
        case .deletion: return Color(nsColor: .textColor)
        case .context:  return .secondary
        case .header:   return .secondary
        }
    }

    private func background(for line: GitDiffLine) -> Color {
        switch line.type {
        case .addition: return Color.green.opacity(0.12)
        case .deletion: return Color.red.opacity(0.12)
        case .context:  return Color.clear
        case .header:   return Color.blue.opacity(0.12)
        }
    }
}
