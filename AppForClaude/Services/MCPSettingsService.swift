//
//  MCPSettingsService.swift
//  AppForClaude
//
//  Reads and writes the Claude Code MCP server configuration in
//  ~/.claude/settings.json.  Only the "mcpServers" key is managed here;
//  every other key in the file is preserved untouched.  No values are
//  ever logged — env entries may contain secrets and stay on disk/UI only.
//

import Foundation

// MARK: - Model

/// One MCP server entry as stored under `mcpServers` in settings.json.
struct MCPServer: Identifiable, Equatable {
    var id: String { name }
    var name: String
    var command: String
    var args: [String]
    var env: [String: String]

    /// One-line rendering of the invocation for the settings list.
    var summary: String {
        ([command] + args).joined(separator: " ")
    }
}

// MARK: - Service

final class MCPSettingsService {

    /// Shared instance using the current user's home directory.
    static let shared = MCPSettingsService()

    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    /// `~/.claude/settings.json`
    var settingsFileURL: URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/settings.json")
    }

    /// Load the configured MCP servers.  A missing or unreadable file
    /// simply returns an empty list.
    func loadServers() -> [MCPServer] {
        let url = settingsFileURL
        guard fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let servers = root["mcpServers"] as? [String: Any] else {
            return []
        }

        return servers
            .compactMap { (name, raw) -> MCPServer? in
                guard let entry = raw as? [String: Any] else { return nil }
                return MCPServer(
                    name: name,
                    command: entry["command"] as? String ?? "",
                    args: entry["args"] as? [String] ?? [],
                    env: entry["env"] as? [String: String] ?? [:]
                )
            }
            .sorted { $0.name < $1.name }
    }

    /// Persist the full server list, merging `mcpServers` back into the
    /// existing settings.json (creating the file and ~/.claude if needed).
    func save(servers: [MCPServer]) throws {
        let url = settingsFileURL

        var root: [String: Any] = [:]
        if fileManager.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url),
           let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = existing
        }

        var mcpServers: [String: Any] = [:]
        for server in servers {
            var entry: [String: Any] = ["command": server.command]
            if !server.args.isEmpty { entry["args"] = server.args }
            if !server.env.isEmpty { entry["env"] = server.env }
            mcpServers[server.name] = entry
        }
        root["mcpServers"] = mcpServers

        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .sortedKeys]
        )
        try data.write(to: url, options: .atomic)
    }
}
