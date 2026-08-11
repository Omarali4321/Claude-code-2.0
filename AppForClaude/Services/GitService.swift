//
//  GitService.swift
//  AppForClaude
//
//  Asynchronous wrapper around the `git` CLI for the Git panel.
//  Commands are executed via Process on a background queue; results
//  are delivered on the main queue.  No secrets or API keys are used.
//

import Foundation

// MARK: - Models

/// The change status of a single tracked file.
enum GitChangeType: String, CaseIterable {
    case modified  = "M"
    case added     = "A"
    case deleted   = "D"
    case renamed   = "R"
    case untracked = "?"
    case conflicted = "U"

    var displayName: String {
        switch self {
        case .modified:   return "Modified"
        case .added:      return "Added"
        case .deleted:    return "Deleted"
        case .renamed:    return "Renamed"
        case .untracked:  return "New"
        case .conflicted: return "Conflict"
        }
    }

    var systemImage: String {
        switch self {
        case .modified:   return "pencil"
        case .added:      return "plus.circle"
        case .deleted:    return "minus.circle"
        case .renamed:    return "arrow.right.circle"
        case .untracked:  return "questionmark.circle"
        case .conflicted: return "exclamationmark.triangle"
        }
    }

    var color: String {
        switch self {
        case .modified:   return "orange"
        case .added:      return "green"
        case .deleted:    return "red"
        case .renamed:    return "blue"
        case .untracked:  return "purple"
        case .conflicted: return "red"
        }
    }
}

/// A single file change in the working tree.
struct GitFileChange: Identifiable {
    let id = UUID()
    let path: String
    let changeType: GitChangeType
    var isStaged: Bool

    /// The filename for display (last path component).
    var displayName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

/// Snapshot of the current git state for a project directory.
struct GitStatus {
    var branch: String = "main"
    var isDetached: Bool = false
    var upstream: String? = nil
    var ahead: Int = 0
    var behind: Int = 0
    var stagedFiles: [GitFileChange] = []
    var unstagedFiles: [GitFileChange] = []
    var untrackedFiles: [GitFileChange] = []
    var hasUncommittedChanges: Bool { !stagedFiles.isEmpty || !unstagedFiles.isEmpty || !untrackedFiles.isEmpty }
    var lastCommitMessage: String = ""
    var lastCommitDate: Date? = nil
}

/// A single commit for the log view.
struct GitCommit: Identifiable {
    let id: String   // full SHA hash
    let shortHash: String
    let message: String
    let author: String
    let date: Date
}

/// The result of a git diff for one file.
struct GitDiff: Identifiable {
    let path: String
    let hunks: [GitDiffHunk]

    var id: String { path }
}

struct GitDiffHunk: Identifiable {
    let id = UUID()
    let header: String      // e.g. "@@ -1,3 +1,4 @@"
    let lines: [GitDiffLine]
}

struct GitDiffLine: Identifiable {
    let id = UUID()
    let type: GitDiffLineType
    let content: String

    enum GitDiffLineType {
        case context      // unchanged
        case addition     // + line
        case deletion     // - line
        case header       // @@ header
    }
}

// MARK: - GitService

final class GitService: @unchecked Sendable {

    /// Shared instance using the default git binary.
    static let shared = GitService()

    private let gitPath: String
    private let queue = DispatchQueue(label: "com.appforclaude.gitservice", qos: .userInitiated)

    init(gitPath: String = "/usr/bin/git") {
        self.gitPath = gitPath
    }

    // MARK: - Status

    /// Fetch the full git status for a project directory.
    func getStatus(for projectPath: String) async -> GitStatus {
        await withCheckedContinuation { continuation in
            queue.async {
                var status = GitStatus()

                // Branch
                let branchOutput = self.run(args: ["rev-parse", "--abbrev-ref", "HEAD"], in: projectPath)
                status.branch = branchOutput.trimmingCharacters(in: .whitespacesAndNewlines)

                // Detached HEAD check
                let symbolicRef = self.run(args: ["symbolic-ref", "HEAD"], in: projectPath)
                status.isDetached = symbolicRef.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

                // Upstream + ahead/behind
                let upstreamOutput = self.run(args: ["rev-parse", "--abbrev-ref", "@{upstream}"], in: projectPath)
                if !upstreamOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    status.upstream = upstreamOutput.trimmingCharacters(in: .whitespacesAndNewlines)
                    let abOutput = self.run(args: ["rev-list", "--left-right", "--count", "@{upstream}...HEAD"], in: projectPath)
                    let parts = abOutput.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\t")
                    if parts.count == 2 {
                        status.behind = Int(parts[0]) ?? 0
                        status.ahead = Int(parts[1]) ?? 0
                    }
                }

                // Porcelain status
                let porcelain = self.run(args: ["status", "--porcelain", "-u"], in: projectPath)
                for line in porcelain.components(separatedBy: "\n") where !line.isEmpty {
                    let changeType: GitChangeType
                    let path: String
                    let isStaged: Bool

                    let prefix = line.prefix(2)
                    let filePath = String(line.dropFirst(3)) // "XY path" → "path" (drop "XY ")

                    if prefix == "??" {
                        changeType = .untracked
                        isStaged = false
                        path = filePath
                    } else {
                        let indexChar = prefix.first ?? " "
                        let workChar = prefix.last ?? " "
                        path = filePath

                        if indexChar == "?" {
                            changeType = .untracked
                            isStaged = false
                        } else if indexChar == "U" || workChar == "U" {
                            changeType = .conflicted
                            isStaged = true
                        } else if indexChar != " " && indexChar != "?" {
                            // Staged change
                            switch indexChar {
                            case "M": changeType = .modified
                            case "A": changeType = .added
                            case "D": changeType = .deleted
                            case "R": changeType = .renamed
                            default: changeType = .modified
                            }
                            isStaged = true
                        } else {
                            // Unstaged change
                            switch workChar {
                            case "M": changeType = .modified
                            case "D": changeType = .deleted
                            default: changeType = .modified
                            }
                            isStaged = false
                        }
                    }

                    let fileChange = GitFileChange(path: path, changeType: changeType, isStaged: isStaged)
                    if isStaged {
                        status.stagedFiles.append(fileChange)
                    } else if changeType == .untracked {
                        status.untrackedFiles.append(fileChange)
                    } else {
                        status.unstagedFiles.append(fileChange)
                    }
                }

                // Last commit
                let logOutput = self.run(args: ["log", "-1", "--format=%s"], in: projectPath)
                status.lastCommitMessage = logOutput.trimmingCharacters(in: .whitespacesAndNewlines)

                continuation.resume(returning: status)
            }
        }
    }

    // MARK: - Diff

    /// Get the diff for a single file. If staged, shows the staged diff;
    /// otherwise shows the working-tree diff.
    func getDiff(for filePath: String, staged: Bool, projectPath: String) async -> GitDiff? {
        await withCheckedContinuation { continuation in
            queue.async {
                var args = ["diff"]
                if staged { args.append("--cached") }
                args.append("--")
                args.append(filePath)

                let output = self.run(args: args, in: projectPath)
                let hunks = self.parseDiffHunks(output)
                continuation.resume(returning: GitDiff(path: filePath, hunks: hunks))
            }
        }
    }

    // MARK: - Commit Log

    /// Fetch recent commits.
    func getLog(count: Int = 20, projectPath: String) async -> [GitCommit] {
        await withCheckedContinuation { continuation in
            queue.async {
                let output = self.run(
                    args: ["log", "-\(count)", "--format=%H\t%h\t%s\t%an\t%aI"],
                    in: projectPath
                )
                var commits: [GitCommit] = []
                for line in output.components(separatedBy: "\n") where !line.isEmpty {
                    let parts = line.split(separator: "\t", maxSplits: 4)
                    guard parts.count >= 5 else { continue }
                    let formatter = ISO8601DateFormatter()
                    commits.append(GitCommit(
                        id: String(parts[0]),
                        shortHash: String(parts[1]),
                        message: String(parts[2]),
                        author: String(parts[3]),
                        date: formatter.date(from: String(parts[4])) ?? Date()
                    ))
                }
                continuation.resume(returning: commits)
            }
        }
    }

    // MARK: - Stage / Unstage / Commit

    /// Stage a file.
    func stage(_ filePath: String, projectPath: String) async {
        await withCheckedContinuation { continuation in
            queue.async {
                _ = self.run(args: ["add", "--", filePath], in: projectPath)
                continuation.resume()
            }
        }
    }

    /// Unstage a file.
    func unstage(_ filePath: String, projectPath: String) async {
        await withCheckedContinuation { continuation in
            queue.async {
                _ = self.run(args: ["reset", "HEAD", "--", filePath], in: projectPath)
                continuation.resume()
            }
        }
    }

    /// Discard working-tree changes for a file (checkout).
    func discard(_ filePath: String, projectPath: String) async {
        await withCheckedContinuation { continuation in
            queue.async {
                _ = self.run(args: ["checkout", "--", filePath], in: projectPath)
                continuation.resume()
            }
        }
    }

    /// Stage all files.
    func stageAll(projectPath: String) async {
        await withCheckedContinuation { continuation in
            queue.async {
                _ = self.run(args: ["add", "-A"], in: projectPath)
                continuation.resume()
            }
        }
    }

    /// Unstage all files.
    func unstageAll(projectPath: String) async {
        await withCheckedContinuation { continuation in
            queue.async {
                _ = self.run(args: ["reset", "HEAD"], in: projectPath)
                continuation.resume()
            }
        }
    }

    /// Create a commit with the given message.
    func commit(message: String, projectPath: String) async -> String? {
        await withCheckedContinuation { continuation in
            queue.async {
                let output = self.run(args: ["commit", "-m", message], in: projectPath)
                continuation.resume(returning: output.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    // MARK: - Branches

    /// List local branches.
    func getBranches(projectPath: String) async -> [String] {
        await withCheckedContinuation { continuation in
            queue.async {
                let output = self.run(args: ["branch", "--list"], in: projectPath)
                let branches = output.components(separatedBy: "\n")
                    .map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "* ", with: "") }
                    .filter { !$0.isEmpty }
                continuation.resume(returning: branches)
            }
        }
    }

    // MARK: - Private helpers

    /// Run a git command and return its stdout.
    @discardableResult
    private func run(args: [String], in directory: String) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: gitPath)
        process.arguments = args
        process.currentDirectoryURL = URL(fileURLWithPath: directory)

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return ""
        }

        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// Parse unified diff output into structured hunks.
    private func parseDiffHunks(_ diff: String) -> [GitDiffHunk] {
        var hunks: [GitDiffHunk] = []
        var currentLines: [GitDiffLine] = []
        var currentHeader = ""

        for rawLine in diff.components(separatedBy: "\n") {
            if rawLine.hasPrefix("@@") {
                // Save previous hunk
                if !currentLines.isEmpty || !currentHeader.isEmpty {
                    hunks.append(GitDiffHunk(header: currentHeader, lines: currentLines))
                }
                currentHeader = rawLine
                currentLines = []
            } else if rawLine.hasPrefix("---") || rawLine.hasPrefix("+++") ||
                        rawLine.hasPrefix("diff ") || rawLine.hasPrefix("index ") ||
                        rawLine.hasPrefix("new ") || rawLine.hasPrefix("old ") {
                // Skip diff metadata
                continue
            } else if rawLine.hasPrefix("+") {
                currentLines.append(GitDiffLine(type: .addition, content: String(rawLine.dropFirst())))
            } else if rawLine.hasPrefix("-") {
                currentLines.append(GitDiffLine(type: .deletion, content: String(rawLine.dropFirst())))
            } else if !rawLine.isEmpty {
                currentLines.append(GitDiffLine(type: .context, content: rawLine))
            }
        }

        // Last hunk
        if !currentLines.isEmpty || !currentHeader.isEmpty {
            hunks.append(GitDiffHunk(header: currentHeader, lines: currentLines))
        }

        return hunks
    }
}
