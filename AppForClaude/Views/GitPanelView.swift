//
//  GitPanelView.swift
//  AppForClaude
//
//  Git panel for the active project: branch summary, staged/unstaged/
//  untracked changes, a commit composer, and a click-through to the
//  diff view.  Backed by `GitViewModel` / `GitService`.
//

import SwiftUI

struct GitPanelView: View {
    let projectPath: String

    @StateObject private var viewModel: GitViewModel
    @State private var selectedDiff: GitDiff?
    @State private var confirmDiscard: GitFileChange?

    init(projectPath: String) {
        self.projectPath = projectPath
        _viewModel = StateObject(wrappedValue: GitViewModel(projectPath: projectPath))
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider()

            if viewModel.status.branch.isEmpty {
                Text("Not a git repository")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        branchCard
                        commitComposer
                        changesSection(title: "Staged", files: viewModel.status.stagedFiles, accent: .green)
                        changesSection(title: "Changes", files: viewModel.status.unstagedFiles, accent: .orange)
                        changesSection(title: "Untracked", files: viewModel.status.untrackedFiles, accent: .purple)
                        recentCommits
                    }
                    .padding(10)
                }
            }
        }
        .onAppear { viewModel.refresh() }
        .onChange(of: projectPath) { viewModel.refresh() }
        .sheet(item: $selectedDiff) { diff in
            DiffView(diff: diff, onToggleStaged: nil)
        }
        .confirmationDialog(
            "Discard changes",
            isPresented: Binding(
                get: { confirmDiscard != nil },
                set: { if !$0 { confirmDiscard = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Discard", role: .destructive) {
                if let file = confirmDiscard {
                    viewModel.discard(file)
                }
                confirmDiscard = nil
            }
            Button("Cancel", role: .cancel) { confirmDiscard = nil }
        } message: {
            Text("This permanently discards working-tree changes to “\(confirmDiscard?.displayName ?? "")”. This cannot be undone.")
        }
        .onReceive(NotificationCenter.default.publisher(for: .gitRefreshRequested)) { _ in
            viewModel.refresh()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Label("Git", systemImage: "chevron.left.forwardslash.chevron.right")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            Spacer()
            if viewModel.isLoading {
                ProgressView()
                    .controlSize(.mini)
                    .padding(.trailing, 4)
            }
            Button(action: { viewModel.refresh() }) {
                Label("Refresh", systemImage: "arrow.clockwise")
                    .labelStyle(.iconOnly)
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help("Refresh git status")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: - Branch card

    private var branchCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.caption)
                    .foregroundStyle(.blue)
                Text(viewModel.status.branch)
                    .font(.callout)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Spacer()
                if viewModel.status.ahead > 0 || viewModel.status.behind > 0 {
                    HStack(spacing: 4) {
                        if viewModel.status.ahead > 0 {
                            Label("\(viewModel.status.ahead)", systemImage: "arrow.up")
                                .labelStyle(.iconOnly)
                            Text("\(viewModel.status.ahead)")
                        }
                        if viewModel.status.behind > 0 {
                            Label("\(viewModel.status.behind)", systemImage: "arrow.down")
                                .labelStyle(.iconOnly)
                            Text("\(viewModel.status.behind)")
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }

            if !viewModel.status.lastCommitMessage.isEmpty {
                Text(viewModel.status.lastCommitMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 0.5)
        )
    }

    // MARK: - Commit composer

    private var commitComposer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button(action: viewModel.stageAll) {
                    Label("Stage All", systemImage: "plus.square.on.square")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Stage all changes")

                Button(action: viewModel.unstageAll) {
                    Label("Unstage All", systemImage: "minus.square.on.square")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(viewModel.status.stagedFiles.isEmpty)
                .help("Unstage all changes")
            }

            TextField("Commit message", text: $viewModel.commitMessage, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...3)
                .font(.caption)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onSubmit { viewModel.commit() }

            HStack {
                Button(action: viewModel.commit) {
                    Label("Commit", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!viewModel.canCommit)
                .help("Commit staged changes")

                Spacer()

                if !viewModel.status.untrackedFiles.isEmpty {
                    Text("\(viewModel.status.untrackedFiles.count) new file(s)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .lineLimit(3)
            }

            if let action = viewModel.lastActionResult {
                Text(action)
                    .font(.caption2)
                    .foregroundStyle(.green)
                    .lineLimit(2)
                    .task {
                        // Clear the toast after a few seconds.
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                        await MainActor.run { viewModel.lastActionResult = nil }
                    }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    // MARK: - Changes section

    private func changesSection(
        title: String,
        files: [GitFileChange],
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title) (\(files.count))")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            if files.isEmpty {
                Text("Nothing here")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 2)
            } else {
                ForEach(files) { file in
                    GitFileRow(
                        file: file,
                        accent: accent,
                        onToggleStaged: { viewModel.toggleStaged(file) },
                        onShowDiff: {
                            Task {
                                selectedDiff = await viewModel.diff(for: file.path, staged: file.isStaged)
                            }
                        },
                        onDiscard: { confirmDiscard = file }
                    )
                }
            }
        }
    }

    // MARK: - Recent commits

    private var recentCommits: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recent Commits")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            if viewModel.log.isEmpty {
                Text("No commits yet")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(viewModel.log.prefix(8)) { commit in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(commit.shortHash)
                            .font(.caption2)
                            .monospaced()
                            .foregroundStyle(.secondary)
                        Text(commit.message)
                            .font(.caption2)
                            .lineLimit(1)
                        Spacer()
                        Text(relativeDate(commit.date))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Single change row

private struct GitFileRow: View {
    let file: GitFileChange
    let accent: Color
    let onToggleStaged: () -> Void
    let onShowDiff: () -> Void
    var onDiscard: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onToggleStaged) {
                Image(systemName: file.isStaged ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(file.isStaged ? accent : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(file.isStaged ? "Unstage" : "Stage")

            Button(action: onShowDiff) {
                Label(file.displayName, systemImage: file.changeType.systemImage)
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .help(file.path)

            Spacer()

            if let onDiscard {
                Button(action: onDiscard) {
                    Image(systemName: "trash")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Discard changes")
            }
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
        )
    }
}
