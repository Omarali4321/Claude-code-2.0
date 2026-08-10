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
                            MarkdownBodyView(text: text)
                        case .code(let language, let code):
                            CodeBlockView(language: language, code: code)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Markdown Body (headings, paragraphs, blockquotes, dividers)

/// Parses a block of text and renders it as a SwiftUI view tree that understands
/// markdown headings (`#`–`######`), blockquotes (`>`), horizontal rules
/// (`---`/`***`/`___`), and paragraphs.  Inline formatting (bold, italic,
/// links, inline code) is handled by `AttributedString` via `.inlineOnlyPreservingWhitespace`.
private struct MarkdownBodyView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let level, let content):
                    Text(inline(content))
                        .font(headingFont(for: level))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                case .text(let content):
                    Text(inline(content))
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                case .quote(let content):
                    Text(inline(content))
                        .italic()
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .padding(.leading, 10)
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 1)
                                .fill(Color.secondary.opacity(0.35))
                                .frame(width: 2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                case .divider:
                    Divider()
                        .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: - Block parsing

    private enum Block: Hashable {
        case heading(level: Int, text: String)
        case text(String)
        case quote(String)
        case divider
    }

    private var blocks: [Block] {
        var result: [Block] = []
        var paragraph: [String] = []
        var quote: [String] = []

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            result.append(.text(paragraph.joined(separator: "\n")))
            paragraph = []
        }

        func flushQuote() {
            guard !quote.isEmpty else { return }
            result.append(.quote(quote.joined(separator: "\n")))
            quote = []
        }

        for rawLine in text.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            // Empty line → flush current block
            if trimmed.isEmpty {
                flushParagraph()
                flushQuote()
                continue
            }

            // Horizontal rule: ---, ***, ___
            if isDivider(trimmed) {
                flushParagraph()
                flushQuote()
                result.append(.divider)
                continue
            }

            // Heading: # … ######
            if let level = headingLevel(trimmed) {
                flushParagraph()
                flushQuote()
                let content = String(trimmed.dropFirst(level)).trimmingCharacters(in: .whitespaces)
                guard !content.isEmpty else { continue }
                result.append(.heading(level: level, text: content))
                continue
            }

            // Blockquote: > text
            if trimmed.hasPrefix(">") {
                flushParagraph()
                let content = String(trimmed.dropFirst(1)).trimmingCharacters(in: .whitespaces)
                quote.append(content)
                continue
            }

            // Continuation of non-empty line → paragraph
            if !quote.isEmpty {
                flushQuote()
            }
            paragraph.append(rawLine.trimmingCharacters(in: .whitespaces))
        }

        flushQuote()
        flushParagraph()
        return result
    }

    /// Returns the heading level (1–6) if the line is a valid heading, else `nil`.
    private func headingLevel(_ line: String) -> Int? {
        var count = 0
        for ch in line {
            if ch == "#" { count += 1 } else { break }
        }
        guard count >= 1 && count <= 6 else { return nil }
        guard line.count > count else { return nil } // must have content after hashes
        let nextCharIndex = line.index(line.startIndex, offsetBy: count)
        guard line[nextCharIndex].isWhitespace else { return nil } // must be followed by space
        return count
    }

    /// Returns true if the line is a horizontal rule (3+ of -, *, or _).
    private func isDivider(_ line: String) -> Bool {
        guard line.count >= 3 else { return false }
        let chars = Set(line)
        return chars == ["-"] || chars == ["*"] || chars == ["_"]
    }

    // MARK: - Heading fonts

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1:  return .system(size: 22, weight: .bold)
        case 2:  return .system(size: 19, weight: .bold)
        case 3:  return .system(size: 16, weight: .semibold)
        case 4:  return .system(size: 15, weight: .semibold)
        case 5:  return .system(size: 14, weight: .semibold)
        default: return .system(size: 13, weight: .semibold)
        }
    }

    // MARK: - Inline markdown

    /// Renders inline markdown (bold, italic, links, inline code) via
    /// `AttributedString`, preserving whitespace between paragraphs.
    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
    }
}
