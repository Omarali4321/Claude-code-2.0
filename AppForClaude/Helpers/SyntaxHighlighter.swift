//
//  SyntaxHighlighter.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation
import SwiftUI

/// A run of highlighted code text with its display color.
struct SyntaxToken {
    let text: String
    let color: Color
}

/// Minimal, regex-based syntax highlighting for common languages.
///
/// Tracks comments, strings, numbers, and a per-language keyword set. Unknown
/// languages fall back to plain monochrome text.
enum SyntaxHighlighter {

    static func highlight(_ code: String, language: String?) -> [SyntaxToken] {
        let keywordSet = keywords(for: language)
        let commentPattern: String?
        switch language?.lowercased() {
        case "python", "ruby", "bash", "sh", "zsh", "shell", "yaml", "yml", "toml", "makefile":
            commentPattern = #"(#[^\n]*)"#
        case "html", "xml", "css":
            commentPattern = #"(<!--[\s\S]*?-->)"#
        default:
            commentPattern = #"(\/\/[^\n]*|\/\*[\s\S]*?\*\/)"#
        }

        // Match order matters: comments and strings win over keywords/numbers.
        var patterns: [(NSRegularExpression, SyntaxKind)] = []
        if let commentPattern {
            patterns.append((try! NSRegularExpression(pattern: commentPattern), .comment))
        }
        patterns.append((try! NSRegularExpression(pattern: #""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'"#), .string))
        patterns.append((try! NSRegularExpression(pattern: #"\b\d+(?:\.\d+)?\b"#), .number))

        let nsRange = NSRange(code.startIndex..., in: code)

        // Assign each character a kind, with later (higher priority) rules winning.
        var kinds = [SyntaxKind?](repeating: nil, count: code.utf16.count)
        for (regex, kind) in patterns {
            regex.enumerateMatches(in: code, range: nsRange) { match, _, _ in
                guard let match else { return }
                for i in match.range.location..<(match.range.location + match.range.length) {
                    kinds[i] = kind
                }
            }
        }

        // Assign keyword colors where no comment/string/number already matched.
        for keyword in keywordSet {
            let kwRegex = try! NSRegularExpression(pattern: #"\b\#(NSRegularExpression.escapedPattern(for: keyword))\b"#)
            kwRegex.enumerateMatches(in: code, range: nsRange) { match, _, _ in
                guard let match, kinds[match.range.location] == nil else { return }
                for i in match.range.location..<(match.range.location + match.range.length) {
                    kinds[i] = .keyword
                }
            }
        }

        // Walk the UTF-16 indices and coalesce into runs.
        let utf16 = code.utf16
        var tokens: [SyntaxToken] = []
        var startIndex = 0
        var currentKind: SyntaxKind? = kinds.isEmpty ? nil : kinds[0]

        for (offset, _) in utf16.enumerated() {
            let kind = kinds[offset]
            if kind != currentKind {
                if let currentKind, offset > startIndex {
                    tokens.append(makeToken(code: code, start: startIndex, end: offset, kind: currentKind))
                }
                startIndex = offset
                currentKind = kind
            }
        }
        if startIndex < utf16.count, let currentKind {
            tokens.append(makeToken(code: code, start: startIndex, end: utf16.count, kind: currentKind))
        }

        return tokens
    }

    // MARK: - Private

    private enum SyntaxKind {
        case comment
        case string
        case number
        case keyword
    }

    private static func makeToken(code: String, start: Int, end: Int, kind: SyntaxKind) -> SyntaxToken {
        let startIndex = String.Index(utf16Offset: start, in: code)
        let endIndex = String.Index(utf16Offset: end, in: code)
        let text = String(code[startIndex..<endIndex])
        return SyntaxToken(text: text, color: color(for: kind))
    }

    private static func color(for kind: SyntaxKind) -> Color {
        switch kind {
        case .comment: return .secondary
        case .string: return .green
        case .number: return .orange
        case .keyword: return .purple
        }
    }

    private static func keywords(for language: String?) -> Set<String> {
        switch language?.lowercased() {
        case "swift":
            return ["let", "var", "func", "return", "if", "else", "guard", "for", "in",
                    "while", "switch", "case", "default", "break", "continue", "struct",
                    "class", "enum", "protocol", "extension", "import", "init", "self",
                    "nil", "true", "false", "try", "catch", "throw", "throws", "async",
                    "await", "actor", "static", "final", "override", "private", "public",
                    "internal", "fileprivate", "open", "defer", "where", "as", "is",
                    "some", "any", "indirect", "lazy", "weak", "unowned", "associatedtype", "typealias"]
        case "python":
            return ["def", "return", "if", "elif", "else", "for", "while", "in", "import",
                    "from", "class", "try", "except", "finally", "with", "as", "lambda",
                    "True", "False", "None", "pass", "break", "continue", "global", "nonlocal",
                    "raise", "yield", "assert", "del", "and", "or", "not", "is"]
        case "javascript", "js", "jsx", "typescript", "ts", "tsx":
            return ["function", "return", "if", "else", "for", "while", "const", "let",
                    "var", "new", "class", "extends", "import", "export", "from", "default",
                    "try", "catch", "finally", "throw", "async", "await", "true", "false",
                    "null", "undefined", "typeof", "instanceof", "in", "of", "this",
                    "switch", "case", "break", "continue", "interface", "type", "enum", "public", "private"]
        case "bash", "sh", "zsh", "shell":
            return ["if", "then", "else", "elif", "fi", "for", "while", "do", "done", "case",
                    "esac", "function", "return", "echo", "export", "local", "source", "read",
                    "set", "shift", "exit", "in", "true", "false", "sudo", "cd", "ls", "mkdir",
                    "rm", "cp", "mv", "grep", "cat", "curl", "git", "which"]
        case "objective-c", "objc", "c", "cpp", "c++", "csharp", "cs", "java", "kotlin":
            return ["return", "if", "else", "for", "while", "switch", "case", "break",
                    "continue", "class", "struct", "interface", "enum", "public", "private",
                    "protected", "static", "final", "void", "int", "float", "double", "bool",
                    "true", "false", "null", "nil", "new", "this", "self", "import", "using",
                    "try", "catch", "throw", "throws", "extends", "implements", "const", "let", "var"]
        default:
            return []
        }
    }
}
