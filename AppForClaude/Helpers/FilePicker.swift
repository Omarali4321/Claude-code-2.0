//
//  FilePicker.swift
//  AppForClaude
//
//  Created on 2026-08-11.
//

import AppKit
import SwiftUI

/// SwiftUI-friendly wrapper around `NSOpenPanel` for attaching files to a
/// message. Returns zero or more selected URLs; cancelled → empty array.
enum FilePicker {

    /// Presents a file picker allowing multiple selection.
    @MainActor
    static func pickFiles(defaultDirectory: URL? = nil) async -> [URL] {
        await withCheckedContinuation { continuation in
            let panel = NSOpenPanel()
            panel.title = "Attach Files"
            panel.message = "Select files to include with your message."
            panel.prompt = "Attach"
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = true
            panel.canCreateDirectories = false

            if let defaultDirectory {
                panel.directoryURL = defaultDirectory
            }

            if panel.runModal() == .OK {
                continuation.resume(returning: panel.urls)
            } else {
                continuation.resume(returning: [])
            }
        }
    }

    /// Reads a file's contents for embedding in a prompt.
    /// Files larger than `maxBytes` (or unreadable/binary) return `nil`.
    static func contents(for url: URL, maxBytes: Int = 200_000) -> String? {
        // Skip anything bigger than the embed budget up front.
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber,
              size.intValue <= maxBytes else {
            return nil
        }

        guard let data = try? Data(contentsOf: url) else { return nil }
        guard data.count <= maxBytes, let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return text
    }
}
