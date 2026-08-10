//
//  DetailView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

struct DetailView: View {
    @ObservedObject var viewModel: ContentViewModel

    var body: some View {
        VStack(spacing: 0) {
            switch viewModel.selectedSidebarItem {
            case .project(let project):
                ProjectDetailView(project: project, viewModel: viewModel)
            case .session(let session):
                ConversationView(session: session, viewModel: viewModel)
            case .settings:
                SettingsView()
            case .none:
                EmptyStateView()
            }
        }
    }
}

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            Text("Welcome to AppForClaude")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Select a project or session from the sidebar to get started")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
