//
//  StatusBarView.swift
//  AppForClaude
//
//  A slim status bar along the bottom of the window showing the active
//  project/session, Claude Code connection state, and terminal status.
//

import SwiftUI

struct StatusBarView: View {
    @ObservedObject var viewModel: ContentViewModel

    /// Observed directly so model / base URL changes in Settings re-render
    /// the status bar live. Points at the shared singleton in production.
    @ObservedObject private var configuration = AppConfiguration.shared

    private var currentProject: Project? {
        if case .session(let session) = viewModel.selectedSidebarItem {
            return viewModel.project(for: session)
        }
        return nil
    }

    private var currentSession: Session? {
        if case .session(let session) = viewModel.selectedSidebarItem {
            return session
        }
        return nil
    }

    var body: some View {
        HStack(spacing: 16) {
            // Project
            HStack(spacing: 4) {
                Image(systemName: "folder")
                    .font(.caption2)
                Text(currentProject?.name ?? "No project")
                    .font(.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)

            Divider()
                .frame(height: 10)

            // Streaming state
            if viewModel.isAnyStreaming {
                HStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Streaming…")
                        .font(.caption)
                }
                .foregroundStyle(.purple)
            } else {
                Label("Idle", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Terminal status for the selected session
            if let session = currentSession {
                HStack(spacing: 4) {
                    Image(systemName: viewModel.isPTYRunning(in: session.id) ? "terminal.fill" : "terminal")
                        .font(.caption2)
                    Text(viewModel.isPTYRunning(in: session.id) ? "Terminal on" : "Terminal off")
                        .font(.caption)
                }
                .foregroundStyle(viewModel.isPTYRunning(in: session.id) ? .green : .secondary)
            }

            Text("Model: \(configuration.model)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Label(configuration.baseURLDisplay, systemImage: "network")
                .font(.caption)
                .foregroundStyle(.secondary)
                .help(configuration.baseURLString)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Status bar")
    }
}
