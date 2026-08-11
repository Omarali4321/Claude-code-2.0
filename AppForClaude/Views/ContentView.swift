//
//  ContentView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = ContentViewModel()
    @State private var columnVisibility = NavigationSplitViewVisibility.all
    @State private var showClearConfirmation = false
    @State private var showCommandPalette = false

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                SidebarView(viewModel: viewModel)
                    .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
            } detail: {
                DetailView(viewModel: viewModel)
            }

            // Global status bar (project, streaming state, terminal status).
            StatusBarView(viewModel: viewModel)
        }
        .frame(minWidth: 900, minHeight: 600)
        .onChange(of: viewModel.selectedSidebarItem) {
            // Load persisted messages when a session is selected.
            if case .session(let session) = viewModel.selectedSidebarItem {
                viewModel.loadMessages(for: session)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .newProject)) { _ in
            viewModel.addProject()
        }
        .onReceive(NotificationCenter.default.publisher(for: .newSession)) { _ in
            viewModel.addSession()
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleSidebar)) { _ in
            withAnimation {
                columnVisibility = columnVisibility == .all ? .detailOnly : .all
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .clearConversation)) { _ in
            showClearConfirmation = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleCommandPalette)) { _ in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                showCommandPalette.toggle()
            }
        }
        .overlay {
            if showCommandPalette {
                CommandPaletteView(viewModel: viewModel, isPresented: $showCommandPalette)
                    .zIndex(100)
            }
        }
        .confirmationDialog("Clear Conversation", isPresented: $showClearConfirmation) {
            Button("Clear", role: .destructive) {
                clearCurrentConversation()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to clear this conversation? This cannot be undone.")
        }
        .onReceive(NotificationCenter.default.publisher(for: .previousSession)) { _ in
            navigateSession(delta: -1)
        }
        .onReceive(NotificationCenter.default.publisher(for: .nextSession)) { _ in
            navigateSession(delta: 1)
        }
    }

    private func clearCurrentConversation() {
        guard case .session(let session) = viewModel.selectedSidebarItem else { return }
        viewModel.messagesBySession[session.id] = []
        viewModel.saveMessages(for: session)
    }

    /// Navigate to the previous/next session in sidebar order (Cmd+[ / Cmd+]).
    private func navigateSession(delta: Int) {
        let sessions = viewModel.sessions
        guard !sessions.isEmpty else { return }

        let currentIndex: Int
        if case .session(let current) = viewModel.selectedSidebarItem,
           let idx = sessions.firstIndex(where: { $0.id == current.id }) {
            currentIndex = idx
        } else {
            // Nothing selected yet: jump to first or last.
            currentIndex = delta > 0 ? -1 : 0
        }

        let newIndex = (currentIndex + delta + sessions.count) % sessions.count
        viewModel.selectedSidebarItem = .session(sessions[newIndex])
    }
}

#Preview {
    ContentView()
}
