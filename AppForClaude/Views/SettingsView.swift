//
//  SettingsView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import AppKit
import SwiftUI

struct SettingsView: View {
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("terminalVisible") private var terminalVisible = false
    @AppStorage("defaultProjectDirectory") private var defaultProjectDirectory = ""
    @State private var claudePath: String = "Loading..."
    @State private var claudeVersion: String = "Loading..."
    @State private var mcpServers: [MCPServer] = []
    @State private var showAddMCPServer = false
    @State private var editingMCPServer: MCPServer?

    /// Observed so the pickers/fields reflect the shared configuration the
    /// backend services actually use. Secrets are stored in the Keychain.
    @ObservedObject private var configuration = AppConfiguration.shared
    private let mcpService = MCPSettingsService.shared

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)
            }

            Section("Conversation") {
                Toggle("Show terminal panel by default", isOn: $terminalVisible)
            }

            Section("Project Defaults") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Default Project Directory")
                        if !defaultProjectDirectory.isEmpty {
                            Text(defaultProjectDirectory)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Button("Choose…") { pickDefaultDirectory() }
                    if !defaultProjectDirectory.isEmpty {
                        Button("Reset") { defaultProjectDirectory = "" }
                            .foregroundStyle(.red)
                    }
                }
            }

            Section("Claude Code") {
                LabeledContent("Discovered Path", value: claudePath)
                LabeledContent("Version", value: claudeVersion)

                TextField("Binary Override (optional)", text: Binding(
                    get: { configuration.claudeBinaryPath ?? "" },
                    set: { configuration.claudeBinaryPath = $0.isEmpty ? nil : $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .help("Leave empty to auto-discover the claude executable.")

                Button("Open Config Directory") {
                    let configPath = FileManager.default.homeDirectoryForCurrentUser
                        .appendingPathComponent(".appforclaude")
                    NSWorkspace.shared.open(configPath)
                }
            }

            Section {
                if mcpServers.isEmpty {
                    Text("No MCP servers configured. Add one to expose its tools to Claude Code.")
                        .foregroundStyle(.secondary)
                }

                ForEach(mcpServers) { server in
                    HStack(spacing: 8) {
                        Button(server.name) { editingMCPServer = server }
                            .buttonStyle(.plain)
                        Spacer()
                        Text(server.summary)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button {
                            removeMCPServer(server)
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                        .help("Remove \(server.name)")
                    }
                }

                Button {
                    showAddMCPServer = true
                } label: {
                    Label("Add MCP Server", systemImage: "plus.circle")
                }
            } header: {
                Text("MCP Servers")
            } footer: {
                Text("MCP servers are started by Claude Code and their tools become available to every session. Stored in ~/.claude/settings.json.")
            }
            .sheet(isPresented: $showAddMCPServer) {
                MCPConfigSheetView { server in
                    addMCPServer(server)
                }
            }
            .sheet(item: $editingMCPServer) { server in
                MCPConfigSheetView(existing: server) { updated in
                    updateMCPServer(updated)
                }
            }

            Section {
                Picker("Model", selection: $configuration.model) {
                    Text("Auto (recommended)").tag("auto")
                    Text("Sonnet").tag("sonnet")
                    Text("Opus").tag("opus")
                    Text("Haiku").tag("haiku")
                }
                .help("Sent as `--model` to Claude Code. Defaults to `auto`.")

                TextField("Base URL", text: $configuration.baseURLString)
                    .textFieldStyle(.roundedBorder)
                    .help("API endpoint used for ANTHROPIC_BASE_URL (e.g. your OmniRoute proxy).")

                SecureField("Auth Token", text: Binding(
                    get: { configuration.authToken },
                    set: { configuration.authToken = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .help("ANTHROPIC_AUTH_TOKEN. OmniRoute expects \"dummy\" when no real key is used.")

                SecureField("API Key", text: Binding(
                    get: { configuration.apiKey },
                    set: { configuration.apiKey = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .help("ANTHROPIC_API_KEY. Leave empty unless calling Anthropic directly.")
            } header: {
                Text("OmniRoute / Claude API")
            } footer: {
                Text("Secrets are stored in the macOS Keychain, never in source code or UserDefaults.")
            }

            Section("About") {
                LabeledContent("Version", value: appVersion)
                LabeledContent("Build", value: appBuild)
            }

            // MARK: Permissions ──────────────────────────────────────────────

            Section {
                Picker("Permission Mode", selection: $configuration.permissionMode) {
                    Text("Auto (recommended)").tag("auto")
                    Text("Accept Edits").tag("acceptEdits")
                    Text("Plan").tag("plan")
                    Text("Manual").tag("manual")
                    Text("Don't Ask").tag("dontAsk")
                    Text("Bypass All").tag("bypassPermissions")
                }
                .help("Sent as --permission-mode to Claude Code CLI.")

                TextField("Allowed Tools", text: $configuration.allowedTools)
                    .textFieldStyle(.roundedBorder)
                    .help("Comma-separated tools to auto-approve (e.g. Read,Edit,Bash(git status:*))")

                TextField("Disallowed Tools", text: $configuration.disallowedTools)
                    .textFieldStyle(.roundedBorder)
                    .help("Comma-separated tools to block (e.g. Edit,Write). Overrides allowedTools.")
            } header: {
                Text("Permissions")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("**Auto** lets Claude auto-approve low-risk reads and deny writes; **Accept Edits** also auto-approves file edits; **Bypass All** disables every permission gate.")
                    Text("Allowed / disallowed tool lists support `Bash(pattern:*)` patterns (e.g. `Bash(git *)`).")
                        .foregroundStyle(configuration.permissionMode == "bypassPermissions" ? .red : .secondary)
                }
                .font(.caption)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            loadClaudeInfo()
            reloadMCPServers()
        }
    }

    // MARK: - MCP Servers

    private func reloadMCPServers() {
        mcpServers = mcpService.loadServers()
    }

    private func addMCPServer(_ server: MCPServer) {
        guard !mcpServers.contains(where: { $0.name == server.name }) else {
            // Names are unique keys in settings.json — refuse duplicates.
            return
        }
        mcpServers.append(server)
        persistMCPServers()
    }

    private func updateMCPServer(_ updated: MCPServer) {
        guard let index = mcpServers.firstIndex(where: { $0.name == updated.name }) else {
            return
        }
        mcpServers[index] = updated
        persistMCPServers()
    }

    private func removeMCPServer(_ server: MCPServer) {
        mcpServers.removeAll { $0.name == server.name }
        persistMCPServers()
    }

    private func persistMCPServers() {
        do {
            try mcpService.save(servers: mcpServers)
        } catch {
            NSLog("Failed to save MCP servers: \(error.localizedDescription)")
        }
    }

    private func pickDefaultDirectory() {
        let panel = NSOpenPanel()
        panel.title = "Default Project Directory"
        panel.message = "New projects will start in this folder."
        panel.prompt = "Choose"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if !defaultProjectDirectory.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: defaultProjectDirectory)
        }
        if panel.runModal() == .OK, let url = panel.url {
            defaultProjectDirectory = url.path
        }
    }

    private func loadClaudeInfo() {
        // Find claude executable
        DispatchQueue.global(qos: .userInitiated).async {
            let execPath = ClaudeEnvironment.findClaudeExecutable(
                override: configuration.claudeBinaryPath
            )

            // Get version by running `claude --version`
            let process = Process()
            process.executableURL = URL(fileURLWithPath: execPath)
            process.arguments = ["--version"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()

            var versionString = "Unknown"
            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let output = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !output.isEmpty {
                    versionString = output
                }
            } catch {
                versionString = "Not found"
            }

            DispatchQueue.main.async {
                claudePath = execPath
                claudeVersion = versionString
            }
        }
    }
}
