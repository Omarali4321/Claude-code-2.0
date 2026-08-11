//
//  GitViewModel.swift
//  AppForClaude
//
//  Observable state for the Git panel: status, diff, commit log and
//  branches.  All git commands run through `GitService` on a background
//  queue; the UI refreshes after each mutation.
//

import Foundation
import Combine

final class GitViewModel: ObservableObject {

    @Published var status: GitStatus = GitStatus()
    @Published var log: [GitCommit] = []
    @Published var branches: [String] = []

    /// True while a git command is in flight (shows a small spinner).
    @Published var isLoading = false

    /// The file currently selected in the changes list.
    @Published var selectedPath: String?

    /// Message text for the commit composer.
    @Published var commitMessage = ""

    /// Non-nil when the last commit failed (e.g. empty commit).
    @Published var errorMessage: String?

    /// Non-nil right after a successful commit (shown as a transient toast).
    @Published var lastActionResult: String?

    private let git: GitService
    private let projectPath: String

    init(projectPath: String, git: GitService = .shared) {
        self.projectPath = projectPath
        self.git = git
    }

    /// Is the working tree clean enough that a commit is meaningful?
    var canCommit: Bool {
        !commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !status.stagedFiles.isEmpty
    }

    // MARK: - Loading

    /// Reload status, log and branches in parallel.
    func refresh() {
        guard !projectPath.isEmpty else { return }
        isLoading = true
        Task {
            async let s = git.getStatus(for: projectPath)
            async let l = git.getLog(count: 20, projectPath: projectPath)
            async let b = git.getBranches(projectPath: projectPath)

            let (status, log, branches) = await (s, l, b)
            await MainActor.run {
                self.status = status
                self.log = log
                self.branches = branches
                self.isLoading = false
            }
        }
    }

    /// Reload only the status (used after stage/unstage/commit).
    func refreshStatus() {
        guard !projectPath.isEmpty else { return }
        Task {
            let s = await git.getStatus(for: projectPath)
            await MainActor.run {
                self.status = s
                self.isLoading = false
            }
        }
    }

    // MARK: - Diff

    /// Fetch the diff for the currently selected file.
    func diff(for path: String, staged: Bool) async -> GitDiff? {
        await git.getDiff(for: path, staged: staged, projectPath: projectPath)
    }

    // MARK: - Mutations

    func toggleStaged(_ file: GitFileChange) {
        isLoading = true
        Task {
            if file.isStaged {
                await git.unstage(file.path, projectPath: projectPath)
            } else {
                await git.stage(file.path, projectPath: projectPath)
            }
            await MainActor.run { self.refreshStatus() }
        }
    }

    func stageAll() {
        isLoading = true
        Task {
            await git.stageAll(projectPath: projectPath)
            await MainActor.run { self.refreshStatus() }
        }
    }

    func unstageAll() {
        isLoading = true
        Task {
            await git.unstageAll(projectPath: projectPath)
            await MainActor.run { self.refreshStatus() }
        }
    }

    /// Discard working-tree changes for a file (destructive — caller confirms).
    func discard(_ file: GitFileChange) {
        isLoading = true
        Task {
            await git.discard(file.path, projectPath: projectPath)
            await MainActor.run { self.refreshStatus() }
        }
    }

    func commit() {
        let message = commitMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }

        isLoading = true
        errorMessage = nil
        Task {
            let result = await git.commit(message: message, projectPath: projectPath)
            await MainActor.run {
                self.isLoading = false
                if let result, !result.contains("nothing to commit") {
                    self.commitMessage = ""
                    self.lastActionResult = result
                } else {
                    self.errorMessage = result
                }
                self.refreshStatus()
            }
        }
    }

    func discardAll() {
        isLoading = true
        Task {
            await git.unstageAll(projectPath: projectPath)
            // Restore tracked files; leave untracked in place.
            for file in status.unstagedFiles {
                await git.discard(file.path, projectPath: projectPath)
            }
            await MainActor.run { self.refreshStatus() }
        }
    }
}
