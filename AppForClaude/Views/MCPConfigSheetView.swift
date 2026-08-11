//
//  MCPConfigSheetView.swift
//  AppForClaude
//
//  Add/edit sheet for a single MCP server entry.  Arguments are entered
//  space-separated on one line; environment variables as KEY=VALUE pairs,
//  one per line.  Values are shown in plain text so users can review what
//  they configured — they are only ever written to ~/.claude/settings.json.
//

import SwiftUI

struct MCPConfigSheetView: View {
    @Environment(\.dismiss) private var dismiss

    private let existingName: String?
    private let onSave: (MCPServer) -> Void

    @State private var name: String
    @State private var command: String
    @State private var argsText: String
    @State private var envText: String

    init(existing: MCPServer? = nil, onSave: @escaping (MCPServer) -> Void) {
        self.existingName = existing?.name
        self.onSave = onSave
        _name    = State(initialValue: existing?.name ?? "")
        _command = State(initialValue: existing?.command ?? "")
        _argsText = State(initialValue: existing?.args.joined(separator: " ") ?? "")
        _envText  = State(initialValue: Self.encodeEnv(existing?.env ?? [:]))
    }

    var body: some View {
        Form {
            TextField("Name", text: $name)
                .disabled(existingName != nil)
                .help("The name is the server's identity — to rename, remove and re-add it.")

            TextField("Command", text: $command)
                .help("e.g. npx, uvx, or an absolute path")

            TextField("Arguments", text: $argsText, axis: .vertical)
                .lineLimit(1...3)
                .font(.body.monospaced())
                .help("Space-separated. Wrap items containing spaces in quotes if needed.")

            TextField("Environment (KEY=VALUE, one per line)", text: $envText, axis: .vertical)
                .lineLimit(3...8)
                .font(.body.monospaced())
                .help("Optional. Environment variables passed to the MCP server.")
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .navigationTitle(existingName == nil ? "Add MCP Server" : "Edit MCP Server")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(existingName == nil ? "Add" : "Save") { save() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
                              || command.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedCommand = command.trimmingCharacters(in: .whitespaces)
        let args = Self.parseArgs(argsText)
        let env = Self.parseEnv(envText)
        onSave(MCPServer(name: trimmedName, command: trimmedCommand, args: args, env: env))
        dismiss()
    }

    // MARK: - Parsing helpers

    /// Split on spaces, honoring simple double-quoted groups.
    private static func parseArgs(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var inQuotes = false

        for char in text {
            switch char {
            case "\"":
                inQuotes.toggle()
            case " " where !inQuotes:
                if !current.isEmpty { tokens.append(current); current = "" }
            default:
                current.append(char)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    private static func parseEnv(_ text: String) -> [String: String] {
        var env: [String: String] = [:]
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: eq)...])
                .trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { env[key] = value }
        }
        return env
    }

    private static func encodeEnv(_ env: [String: String]) -> String {
        env.keys.sorted().map { "\($0)=\(env[$0] ?? "")" }.joined(separator: "\n")
    }
}
