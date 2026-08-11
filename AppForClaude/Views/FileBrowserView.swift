//
//  FileBrowserView.swift
//  AppForClaude
//
//  A disclosure-group file tree for the active project.  Directories
//  expand lazily; files can be opened in the default editor or attached
//  to the current message via the context menu.
//

import SwiftUI

struct FileBrowserView: View {
    let projectPath: String

    /// Called when the user picks "Attach to Message" from a file's
    /// context menu.  The callback receives the file URL.
    var onAttach: ((URL) -> Void)?

    @State private var rootNode: FileNode?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Label("Files", systemImage: "folder")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: refresh) {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .labelStyle(.iconOnly)
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Reload file tree")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()

            // Tree
            if let root = rootNode {
                ScrollView {
                    DisclosureGroup(isExpanded: .constant(true)) {
                        ForEach(root.children ?? []) { node in
                            FileNodeRow(node: node, depth: 0, onAttach: onAttach)
                        }
                    } label: {
                        Text(URL(fileURLWithPath: projectPath).lastPathComponent)
                            .font(.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .padding(8)
                }
            } else {
                Text("No project selected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { refresh() }
        .onChange(of: projectPath) { refresh() }
    }

    private func refresh() {
        guard !projectPath.isEmpty else {
            rootNode = nil
            return
        }
        let url = URL(fileURLWithPath: projectPath)
        let root = FileNode(url: url, isDirectory: true)
        root.loadChildren()
        rootNode = root
    }
}

// MARK: - Single row

private struct FileNodeRow: View {
    @ObservedObject var node: FileNodeObservable
    let depth: Int
    var onAttach: ((URL) -> Void)?

    init(node: FileNode, depth: Int, onAttach: ((URL) -> Void)?) {
        self.node = FileNodeObservable(node: node)
        self.depth = depth
        self.onAttach = onAttach
    }

    var body: some View {
        if node.isDirectory {
            DisclosureGroup {
                if let children = node.children {
                    ForEach(children) { child in
                        FileNodeRow(node: child, depth: depth + 1, onAttach: onAttach)
                    }
                } else {
                    Text("Loading…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, CGFloat(depth + 1) * 12)
                }
            } label: {
                Label(node.name, systemImage: "folder.fill")
                    .font(.caption)
                    .lineLimit(1)
                    .padding(.leading, CGFloat(depth) * 12)
            }
            .onAppear { node.loadChildren() }
            .contextMenu {
                Button("Open in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([node.url])
                }
                if let onAttach {
                    Divider()
                    Button("Attach to Message") {
                        onAttach(node.url)
                    }
                }
            }
        } else {
            Label(node.name, systemImage: fileIcon)
                .font(.caption)
                .lineLimit(1)
                .padding(.leading, CGFloat(depth) * 12 + 18)
                .contextMenu {
                    Button("Open in Editor") {
                        NSWorkspace.shared.open(node.url)
                    }
                    Button("Open in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([node.url])
                    }
                    if let onAttach {
                        Divider()
                        Button("Attach to Message") {
                            onAttach(node.url)
                        }
                    }
                }
                .onTapGesture(count: 2) {
                    NSWorkspace.shared.open(node.url)
                }
        }
    }

    private var fileIcon: String {
        switch node.url.pathExtension.lowercased() {
        case "swift":  return "swift"
        case "py":     return "doc.plaintext"
        case "js","ts","jsx","tsx": return "doc.plaintext"
        case "json":   return "doc.text"
        case "md":     return "doc.richtext"
        case "png","jpg","jpeg","gif","svg","webp": return "photo"
        case "xcodeproj","xcworkspace": return "wrench.and.screwdriver"
        default:       return "doc"
        }
    }
}

// MARK: - Observable wrapper for FileNode

/// Wraps a `FileNode` in an `ObservableObject` so SwiftUI tracks lazy
/// children loads via `objectWillChange.send()`.
final class FileNodeObservable: ObservableObject, Identifiable {
    let id: UUID
    let name: String
    let url: URL
    let isDirectory: Bool

    @Published var children: [FileNode]?

    private let node: FileNode

    init(node: FileNode) {
        self.id = node.id
        self.name = node.name
        self.url = node.url
        self.isDirectory = node.isDirectory
        self.node = node
        self.children = node.children
    }

    func loadChildren() {
        guard isDirectory, children == nil else { return }
        node.loadChildren()
        children = node.children
    }
}
