//
//  MarkdownParser.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

/// A parsed piece of a message: either plain text or a fenced code block.
enum MarkdownSegment: Equatable {
    case text(String)
    case code(language: String?, code: String)
}

/// Splits message content into text runs and fenced code blocks.
///
/// Recognizes ```language ... ``` fences. Anything outside fences is kept as
/// plain text (rendered as-is; full markdown formatting is out of scope).
enum MarkdownParser {

    static func parse(_ content: String) -> [MarkdownSegment] {
        var segments: [MarkdownSegment] = []
        var textBuffer: [String] = []
        var codeLines: [String] = []
        var currentLanguage: String?
        var inCode = false

        func flushText() {
            if !textBuffer.isEmpty {
                segments.append(.text(textBuffer.joined(separator: "\n")))
                textBuffer = []
            }
        }

        func flushCode() {
            if !codeLines.isEmpty {
                segments.append(.code(language: currentLanguage, code: codeLines.joined(separator: "\n")))
                codeLines = []
                currentLanguage = nil
            }
        }

        for line in content.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCode {
                    // Closing fence.
                    flushCode()
                    inCode = false
                } else {
                    // Opening fence; the remainder names the language.
                    flushText()
                    inCode = true
                    let language = String(trimmed.dropFirst(3))
                        .trimmingCharacters(in: .whitespaces)
                    currentLanguage = language.isEmpty ? nil : language
                }
            } else if inCode {
                codeLines.append(line)
            } else {
                textBuffer.append(line)
            }
        }

        if inCode {
            // Unclosed fence: still render the captured lines as code.
            flushCode()
        } else {
            flushText()
        }

        return segments
    }
}
