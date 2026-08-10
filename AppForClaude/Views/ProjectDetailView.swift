//
//  ProjectDetailView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import AppKit
import SwiftUI

struct ProjectDetailView: View {
    let project: Project
    @ObservedObject var viewModel: ContentViewModel
    @State private var showRenameSheet = false
    @State private var showDeleteConfirmation = false
    @State private var newProjectName = ""

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.name)
                        .font(.title2)
                        .fontWeight(.semibold)

                    Text(project.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                Spacer()

                Button(action: { newProjectName = project.name; showRenameSheet = true }) {
                    Label("Rename", systemImage: "pencil")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Rename project")

                Button(action: { showDeleteConfirmation = true }) {
                    Label("Delete", systemImage: "trash")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)
                .help("Delete project")

                Button(action: { viewModel.startSession(for: project) }) {
                    Label("Start Session", systemImage: "play.circle")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .background(.ultraThinMaterial)

            Divider()

            // Project info
            Form {
                Section("Project Information") {
                    LabeledContent("Name", value: project.name)
                    LabeledContent("Path", value: project.path)
                    LabeledContent("Created", value: project.createdAt, format: .dateTime)
                }

                Section("Sessions") {
                    let projectSessions = viewModel.sessions.filter { $0.projectId == project.id }

                    if projectSessions.isEmpty {
                        Text("No sessions yet")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(projectSessions) { session in
                            Button(action: {
                                viewModel.selectedSidebarItem = .session(session)
                            }) {
                                HStack {
                                    Label(session.name, systemImage: "bubble.left.and.bubble.right")
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .sheet(isPresented: $showRenameSheet) {
            VStack(spacing: 16) {
                Text("Rename Project")
                    .font(.headline)

                TextField("Project name", text: $newProjectName)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Cancel") { showRenameSheet = false }
                        .keyboardShortcut(.cancelAction)

                    Button("Rename") {
                        var updated = project
                        updated.name = newProjectName
                        viewModel.updateProject(updated)
                        showRenameSheet = false
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(newProjectName.isEmpty)
                }
            }
            .padding()
            .frame(width: 300)
        }
        .confirmationDialog("Delete Project", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                viewModel.deleteProject(project)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently delete the project and all its sessions. This cannot be undone.")
        }
    }
}
