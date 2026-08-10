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
                LabeledContent("CLI Path", value: claudePath)
                LabeledContent("Version", value: claudeVersion)

                Button("Open Config Directory") {
                    let configPath = FileManager.default.homeDirectoryForCurrentUser
                        .appendingPathComponent(".appforclaude")
                    NSWorkspace.shared.open(configPath)
                }
            }

            Section("About") {
                LabeledContent("Version", value: appVersion)
                LabeledContent("Build", value: appBuild)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            loadClaudeInfo()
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
            let execPath = ClaudeEnvironment.findClaudeExecutable()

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
