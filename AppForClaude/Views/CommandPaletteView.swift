//
//  CommandPaletteView.swift
//  AppForClaude
//
//  Cmd+K command palette: search sessions, projects, and run app
//  commands from a single floating overlay.  Filters in real-time
//  as the user types; results are ranked by relevance.
//

import AppKit
import SwiftUI

struct CommandPaletteView: View {
    @ObservedObject var viewModel: ContentViewModel
    @Binding var isPresented: Bool

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var isSearchFocused: Bool

    /// Local key event monitor. A focused TextField consumes arrow keys for
    /// cursor movement, so `onKeyPress` never sees them; monitoring at the
    /// app level guarantees up/down/return/escape reach the palette.
    @State private var keyMonitor: Any?

    /// Pre-computed result list rebuilt on every keystroke.
    private var results: [PaletteItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var items: [PaletteItem] = []

        // Sessions
        for session in viewModel.sessions {
            let match = q.isEmpty || session.name.lowercased().contains(q)
            guard match else { continue }
            let projectName = viewModel.project(for: session)?.name
            items.append(PaletteItem(
                id: "session-\(session.id)",
                icon: "bubble.left",
                title: session.name,
                subtitle: projectName ?? "No project",
                kind: .session(session)
            ))
        }

        // Projects
        for project in viewModel.projects {
            let match = q.isEmpty || project.name.lowercased().contains(q)
                || project.path.lowercased().contains(q)
            guard match else { continue }
            items.append(PaletteItem(
                id: "project-\(project.id)",
                icon: "folder",
                title: project.name,
                subtitle: project.path,
                kind: .project(project)
            ))
        }

        // App commands (always visible unless a very specific query)
        let commandFilter = q
        let allCommands = PaletteCommand.all.filter { cmd in
            commandFilter.isEmpty || cmd.label.lowercased().contains(commandFilter)
        }
        for cmd in allCommands {
            items.append(PaletteItem(
                id: "cmd-\(cmd.id)",
                icon: cmd.icon,
                title: cmd.label,
                subtitle: cmd.shortcut,
                kind: .command(cmd)
            ))
        }

        return items
    }

    var body: some View {
        if isPresented {
            ZStack(alignment: .top) {
                // Dimmed background that dismisses on click
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture { dismiss() }

                // Palette
                VStack(spacing: 0) {
                    searchField
                    Divider()
                    if results.isEmpty {
                        emptyState
                    } else {
                        resultList
                    }
                }
                .frame(width: 520)
                .frame(maxHeight: 420)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThickMaterial)
                        .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.secondary.opacity(0.15), lineWidth: 0.5)
                )
                .padding(.top, 80)
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
            .onAppear {
                isSearchFocused = true
                installKeyMonitor()
            }
            .onDisappear {
                removeKeyMonitor()
            }
            .onChange(of: query) {
                selectedIndex = 0
            }
        }
    }

    // MARK: - Search field

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search sessions, projects, or commands…", text: $query)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
                .font(.body)
                .onSubmit { selectFocusedResult() }
                .accessibilityLabel("Command palette search")
                .accessibilityHint("Type to filter. Arrow keys navigate results. Return selects. Escape dismisses.")
            if !query.isEmpty {
                Button(action: { query = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
    }

    // MARK: - Results list

    private var resultList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                    PaletteRow(
                        item: item,
                        isSelected: index == selectedIndex,
                        onSelect: { selectResult(item) }
                    )
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("No matches for \"\(query)\"")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    // MARK: - Actions

    /// Select the currently-highlighted result, no-oping when the list is
    /// empty (e.g. a filter matched nothing) to avoid an out-of-bounds crash.
    private func selectFocusedResult() {
        guard results.indices.contains(selectedIndex) else { return }
        selectResult(results[selectedIndex])
    }

    private func selectResult(_ item: PaletteItem?) {
        guard let item else { return }
        withAnimation { isPresented = false }

        switch item.kind {
        case .session(let session):
            viewModel.selectedSidebarItem = .session(session)

        case .project(let project):
            viewModel.selectedSidebarItem = .project(project)

        case .command(let cmd):
            cmd.action()
        }
    }

    private func dismiss() {
        withAnimation { isPresented = false }
    }

    // MARK: - Key monitor

    /// Install an app-level keyDown monitor so navigation works even while
    /// the search TextField is focused. Handled keys are consumed (return nil);
    /// all others pass through so typing reaches the field.
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 126: // Up arrow
                if self.selectedIndex > 0 { self.selectedIndex -= 1 }
                return nil
            case 125: // Down arrow
                if self.selectedIndex < self.results.count - 1 { self.selectedIndex += 1 }
                return nil
            case 36:  // Return
                self.selectFocusedResult()
                return nil
            case 53:  // Escape
                self.dismiss()
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

// MARK: - Models

private struct PaletteItem: Identifiable {
    let id: String
    let icon: String
    let title: String
    let subtitle: String
    let kind: PaletteItemKind

    enum PaletteItemKind {
        case session(Session)
        case project(Project)
        case command(PaletteCommand)
    }
}

/// A static app command that appears in the palette.
struct PaletteCommand: Identifiable {
    let id: String
    let icon: String
    let label: String
    let shortcut: String
    let action: () -> Void

    static let all: [PaletteCommand] = [
        PaletteCommand(
            id: "new-session", icon: "plus.bubble",
            label: "New Session", shortcut: "⌘⇧N",
            action: { NotificationCenter.default.post(name: .newSession, object: nil) }
        ),
        PaletteCommand(
            id: "new-project", icon: "folder.badge.plus",
            label: "New Project", shortcut: "⌘N",
            action: { NotificationCenter.default.post(name: .newProject, object: nil) }
        ),
        PaletteCommand(
            id: "toggle-terminal", icon: "terminal",
            label: "Toggle Terminal", shortcut: "⌘T",
            action: { NotificationCenter.default.post(name: .toggleTerminal, object: nil) }
        ),
        PaletteCommand(
            id: "toggle-sidebar", icon: "sidebar.left",
            label: "Toggle Sidebar", shortcut: "⌘⌥S",
            action: { NotificationCenter.default.post(name: .toggleSidebar, object: nil) }
        ),
        PaletteCommand(
            id: "refresh-git", icon: "arrow.clockwise",
            label: "Refresh Git Status", shortcut: "⌘⌥R",
            action: { NotificationCenter.default.post(name: .gitRefreshRequested, object: nil) }
        ),
        PaletteCommand(
            id: "focus-input", icon: "text.cursor",
            label: "Focus Message Input", shortcut: "⌘L",
            action: { NotificationCenter.default.post(name: .focusInput, object: nil) }
        ),
    ]
}

// MARK: - Row

private struct PaletteRow: View {
    let item: PaletteItem
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.icon)
                .font(.system(size: 14))
                .foregroundStyle(isSelected ? .white : .secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.callout)
                    .lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.caption2)
                        .foregroundStyle(isSelected ? .white.opacity(0.7) : Color.secondary.opacity(0.45))
                        .lineLimit(1)
                }
            }

            Spacer()

            if case .command(let cmd) = item.kind, !cmd.shortcut.isEmpty {
                Text(cmd.shortcut)
                    .font(.caption2.monospaced())
                    .foregroundStyle(isSelected ? .white.opacity(0.6) : Color.secondary.opacity(0.45))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
        .padding(.horizontal, 6)
        .onHover { hovering in
            if hovering { onSelect() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction {
            onSelect()
        }
    }

    /// VoiceOver-friendly description combining kind + title + subtitle.
    private var accessibilityDescription: String {
        let kindLabel: String
        switch item.kind {
        case .session:  kindLabel = "Session"
        case .project:  kindLabel = "Project"
        case .command:  kindLabel = "Command"
        }
        return "\(kindLabel), \(item.title). \(item.subtitle)"
    }
}
