//
//  DirectoryPicker.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import AppKit
import SwiftUI

/// SwiftUI-friendly wrapper around `NSOpenPanel` for selecting a directory.
enum DirectoryPicker {

    /// Presents a folder picker and returns the selected URL, or `nil` if cancelled.
    static func pickDirectory(defaultDirectory: URL? = nil) async -> URL? {
        await MainActor.run {
            let panel = NSOpenPanel()
            panel.title = "Choose a Project Directory"
            panel.message = "Select the folder containing the project you want to work on."
            panel.prompt = "Choose"
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = true

            if let defaultDirectory {
                panel.directoryURL = defaultDirectory
            }

            return panel.runModal() == .OK ? panel.url : nil
        }
    }

    /// Derives a project name from a directory path, e.g. "/Users/foo/myproject" → "myproject".
    static func projectName(from url: URL) -> String {
        url.lastPathComponent.isEmpty ? "Project" : url.lastPathComponent
    }
}
