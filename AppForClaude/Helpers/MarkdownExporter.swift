//
//  MarkdownExporter.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import AppKit
import Foundation

/// Builds a Markdown-formatted transcript of a conversation and writes it to
/// a user-chosen file via `NSSavePanel`.
enum MarkdownExporter {

    /// Show a Save panel and export the messages to the selected `.md` file.
    /// Returns `true` if the file was written, `false` on cancel or error.
    @MainActor
    static func export(_ messages: [Message], sessionName: String) -> Bool {
        let panel = NSSavePanel()
        panel.title = "Export Conversation"
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = sanitizedFilename(sessionName) + ".md"
        panel.canCreateDirectories = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")

        guard panel.runModal() == .OK, let url = panel.url else { return false }

        let markdown = buildMarkdown(messages, sessionName: sessionName)
        do {
            try markdown.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return true
        } catch {
            NSAlert(error: error).runModal()
            return false
        }
    }

    /// Builds a Markdown string from an array of messages.
    static func buildMarkdown(_ messages: [Message], sessionName: String) -> String {
        var out = "# \(sessionName)\n\n"

        for message in messages {
            let role = message.isUser ? "**You**" : "**Claude**"
            let ts = message.timestamp.formatted(date: .abbreviated, time: .shortened)

            out += "\(role) _\(ts)_\n\n"

            if let thinking = message.thinkingContent, !thinking.isEmpty {
                out += "<details><summary>Thinking</summary>\n\n"
                out += "_\(thinking)_\n\n"
                out += "</details>\n\n"
            }

            for toolUse in message.toolUses {
                let icon: String
                switch toolUse.status {
                case .running:  icon = "⏳"
                case .success:  icon = "✅"
                case .error:    icon = "❌"
                }
                out += "\(icon) **Tool: \(toolUse.name)**\n\n"
                if !toolUse.input.isEmpty {
                    out += "```\(toolUse.input)\n```\n\n"
                }
                if let result = toolUse.result, !result.isEmpty {
                    out += "```\n\(result)\n```\n\n"
                }
            }

            if !message.content.isEmpty {
                out += "\(message.content)\n\n"
            }

            out += "---\n\n"
        }

        return out
    }

    /// Remove characters that are unsafe for filenames.
    private static func sanitizedFilename(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics
            .union(.whitespaces)
            .union(CharacterSet(charactersIn: "-_."))
        return String(name.unicodeScalars.filter { allowed.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
            .lowercased()
    }
}
