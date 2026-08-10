//
//  MessageContentView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

/// Renders the full content of an assistant message: thinking block, fenced
/// code blocks with syntax highlighting, tool use cards, and plain text.
struct MessageContentView: View {
    let message: Message

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Internal reasoning, shown collapsed by default.
            if let thinkingContent = message.thinkingContent, !thinkingContent.isEmpty {
                ThinkingBlockView(content: thinkingContent)
            }

            // Tool invocations.
            ForEach(message.toolUses) { toolUse in
                ToolUseView(toolUse: toolUse)
            }

            // Text with embedded code blocks.
            if !message.content.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(MarkdownParser.parse(message.content).enumerated()),
                            id: \.offset) { _, segment in
                        switch segment {
                        case .text(let text):
                            Text(renderedMarkdown(text))
                                .lineSpacing(2)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        case .code(let language, let code):
                            CodeBlockView(language: language, code: code)
                        }
                    }
                }
            }
        }
    }

    /// Renders inline markdown formatting (bold, italic, inline code, links)
    /// via AttributedString, falling back to plain text on malformed input.
    ///
    /// Uses `.inlineOnlyPreservingWhitespace` so the blank lines Claude emits
    /// between paragraphs survive instead of being collapsed into a single
    /// blob. Vertical breathing room is added at the `Text` layer via
    /// `.lineSpacing` (see `body`), which avoids `NSParagraphStyle`'s
    /// `Sendable` pitfalls entirely.
    private func renderedMarkdown(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
    }
}
