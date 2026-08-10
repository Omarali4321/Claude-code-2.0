//
//  SessionWindowView.swift
//  AppForClaude
//
//  A standalone window for a single session (multi-window support). Owns its
//  own ContentViewModel so project/session state loads from disk independently
//  of the main window.
//

import SwiftUI

struct SessionWindowView: View {
    @StateObject private var viewModel = ContentViewModel()
    let sessionId: UUID

    var body: some View {
        Group {
            if let session = viewModel.sessions.first(where: { $0.id == sessionId }) {
                ConversationView(session: session, viewModel: viewModel)
                    .onAppear {
                        viewModel.loadMessages(for: session)
                    }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "questionmark.bubble")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Session not found")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 700, minHeight: 500)
    }
}
