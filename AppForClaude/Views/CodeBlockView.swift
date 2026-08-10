//
//  CodeBlockView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import AppKit
import SwiftUI

/// Renders a fenced code block with a language label, copy button, syntax
/// highlighting, and horizontal scrolling for long lines.
struct CodeBlockView: View {
    let language: String?
    let code: String

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: language label + copy button
            HStack {
                Text(languageLabel)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)

                Spacer()

                Button(action: copyCode) {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(copied ? .green : .secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))

            Divider()

            // Code content
            ScrollView(.horizontal, showsIndicators: false) {
                highlightedText
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.4))
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.2))
        )
        .contextMenu {
            Button("Copy Code") {
                copyCode()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(languageLabel) code block")
        .accessibilityHint("Double-click or use Copy to copy the code")
    }

    private var languageLabel: String {
        language?.isEmpty == false ? language! : "code"
    }

    private var highlightedText: Text {
        let tokens = SyntaxHighlighter.highlight(code, language: language)
        guard !tokens.isEmpty else {
            return Text(code)
        }
        var text = Text("")
        for token in tokens {
            text = text + Text(token.text).foregroundColor(token.color)
        }
        return text
    }

    private func copyCode() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(code, forType: .string)

        withAnimation {
            copied = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            copied = false
        }
    }
}

#Preview {
    CodeBlockView(language: "swift", code: "func hello() {\n    print(\"hi\")\n}")
        .padding()
        .frame(width: 400)
}
