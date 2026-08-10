//
//  SidebarView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import AppKit
import SwiftUI

struct SidebarView: View {
    @ObservedObject var viewModel: ContentViewModel
    @Environment(\.openWindow) private var openWindow

    @State private var searchText = ""
    @State private var renameTarget: SidebarItem?
    @State private var deleteTarget: SidebarItem?
    @State private var renameText = ""
    @State private var showNewSessionSheet = false
    @State private var newSessionName = ""

    private var filteredProjects: [Project] {
        guard !searchText.isEmpty else { return viewModel.projects }
        return viewModel.projects.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private var filteredSessions: [Session] {
        guard !searchText.isEmpty else { return viewModel.sessions }
        return viewModel.sessions.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private var isSearching: Bool { !searchText.isEmpty }

    var body: some View {
        List(selection: $viewModel.selectedSidebarItem) {
            Section("Projects") {
                ForEach(filteredProjects) { project in
                    Label(project.name, systemImage: "folder")
                        .tag(SidebarItem.project(project))
                        .contextMenu {
                            Button("Rename…") { promptRename(.project(project)) }
                            Button("Delete…") { deleteTarget = .project(project) }
                            Divider()
                            Button("Reveal in Finder") { revealInFinder(project.path) }
                        }
                }

                if filteredProjects.isEmpty {
                    Text(isSearching ? "No matching projects" : "No projects")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
            }

            Section("Sessions") {
                ForEach(filteredSessions) { session in
                    Label(session.name, systemImage: "bubble.left.and.bubble.right")
                        .tag(SidebarItem.session(session))
                        .contextMenu {
                            Button("Rename…") { promptRename(.session(session)) }
                            Button("Delete…") { deleteTarget = .session(session) }
                            Divider()
                            Button("Open in New Window") {
                                openWindow(id: "session", value: session.id)
                            }
                        }
                }

                if filteredSessions.isEmpty {
                    Text(isSearching ? "No matching sessions" : "No sessions")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
            }

            Section("Settings") {
                Label("Preferences", systemImage: "gearshape")
                    .tag(SidebarItem.settings)
            }
        }
        .listStyle(.sidebar)
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search projects & sessions")
        .navigationTitle("AppForClaude")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(action: { viewModel.addProject() }) {
                        Label("New Project", systemImage: "folder.badge.plus")
                    }
                    Button(action: {
                        newSessionName = ""
                        showNewSessionSheet = true
                    }) {
                        Label("New Session", systemImage: "plus.bubble")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $renameTarget) { target in
            renameSheet(target)
        }
        .sheet(isPresented: $showNewSessionSheet) {
            newSessionSheet
        }
        .confirmationDialog(
            "Delete",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            presenting: deleteTarget
        ) { item in
            Button("Delete", role: .destructive) {
                confirmDelete(item)
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(deleteMessage(for: item))
        }
        .accessibilityIdentifier("sidebar")
    }

    // MARK: - Context menu actions

    private func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    private func promptRename(_ item: SidebarItem) {
        switch item {
        case .project(let project):
            renameText = project.name
        case .session(let session):
            renameText = session.name
        default:
            return
        }
        renameTarget = item
    }


    private func confirmDelete(_ item: SidebarItem) {
        switch item {
        case .project(let project):
            viewModel.deleteProject(project)
        case .session(let session):
            viewModel.deleteSession(session)
        default:
            break
        }
        deleteTarget = nil
    }

    private func deleteMessage(for item: SidebarItem) -> String {
        switch item {
        case .project(let project):
            return "Delete project \"\(project.name)\"? Its sessions will be deleted too."
        case .session(let session):
            return "Delete session \"\(session.name)\"? All messages will be lost."
        default:
            return "Are you sure?"
        }
    }

    /// Current project, when a project is selected in the sidebar — used to
    /// pre-associate a newly created session.
    private var currentProject: Project? {
        if case .project(let project) = viewModel.selectedSidebarItem {
            return project
        }
        return nil
    }

    @ViewBuilder
    private var newSessionSheet: some View {
        VStack(spacing: 16) {
            Text("New Session")
                .font(.headline)

            if let project = currentProject {
                Text("Project: \(project.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            TextField("Session name", text: $newSessionName)
                .textFieldStyle(.roundedBorder)
                .onSubmit(createSession)

            HStack {
                Button("Cancel") {
                    showNewSessionSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Create") {
                    createSession()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 300)
        .onAppear {
            newSessionName = defaultSessionName
        }
    }

    /// Suggest a name for a brand-new session based on context.
    private var defaultSessionName: String {
        let count = viewModel.sessions.count + 1
        if let project = currentProject {
            return "\(project.name) \(count)"
        }
        return "New Session \(count)"
    }

    private func createSession() {
        viewModel.addSession(named: newSessionName, project: currentProject)
        showNewSessionSheet = false
    }

    @ViewBuilder
    private func renameSheet(_ target: SidebarItem) -> some View {
        VStack(spacing: 16) {
            Text(renameTitle(for: target))
                .font(.headline)

            TextField("Name", text: $renameText)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("Cancel") {
                    renameTarget = nil
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    applyRename(target)
                    renameTarget = nil
                }
                .keyboardShortcut(.defaultAction)
                .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding()
        .frame(width: 300)
    }

    private func renameTitle(for target: SidebarItem) -> String {
        switch target {
        case .project: return "Rename Project"
        case .session: return "Rename Session"
        default: return "Rename"
        }
    }

    private func applyRename(_ target: SidebarItem) {
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        switch target {
        case .project(let project):
            var updated = project
            updated.name = trimmed
            viewModel.updateProject(updated)
        case .session(let session):
            var updated = session
            updated.name = trimmed
            viewModel.updateSession(updated)
        default:
            break
        }
    }
}
