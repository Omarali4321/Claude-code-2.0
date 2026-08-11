//
//  FileNode.swift
//  AppForClaude
//
//  A lightweight, lazily-expanded directory entry for the file browser.
//  Children are loaded on demand (DisclosureGroup expansion) so large
//  project trees don't pay the cost up front.
//

import Foundation

/// Represents one entry in the file browser tree.  Directories can expand
/// to reveal their children; files are leaves.
final class FileNode: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    let isDirectory: Bool

    /// Populated lazily when a directory is first expanded.
    var children: [FileNode]?

    init(url: URL, isDirectory: Bool) {
        self.url = url
        self.name = url.lastPathComponent
        self.isDirectory = isDirectory
    }

    /// Load direct children from disk.  Skips dotfiles and common
    /// noise directories (`.git`, `node_modules`, `DerivedData`, …).
    func loadChildren() {
        guard isDirectory, children == nil else { return }

        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            children = []
            return
        }

        let ignored: Set<String> = [
            ".git", "node_modules", "DerivedData", ".build",
            "dist", ".next", "__pycache__", ".DS_Store",
        ]

        children = items
            .filter { !ignored.contains($0.lastPathComponent) }
            .sorted { lhs, rhs in
                // Directories first, then alphabetical.
                let lhsDir = (try? lhs.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                let rhsDir = (try? rhs.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                if lhsDir != rhsDir { return lhsDir }
                return lhs.lastPathComponent.localizedCaseInsensitiveCompare(rhs.lastPathComponent) == .orderedAscending
            }
            .map { url in
                let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                return FileNode(url: url, isDirectory: isDir)
            }
    }
}
