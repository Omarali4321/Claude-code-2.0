//
//  InspectorContainerView.swift
//  AppForClaude
//
//  Tabbed right-panel inspector: File Browser + Context/Usage.  Shown
//  via `.inspector` on ConversationView, toggled by a toolbar button.
//

import SwiftUI

struct InspectorContainerView: View {
    let session: Session
    @ObservedObject var viewModel: ContentViewModel

    /// Callback when the user picks a file from the browser to attach
    /// to the message input.
    var onAttachFile: ((URL) -> Void)?

    @State private var tab: InspectorTab = .files

    enum InspectorTab: String, CaseIterable {
        case files  = "Files"
        case context = "Context"
        case git    = "Git"
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(InspectorTab.allCases, id: \.self) { t in
                    Text(t.rawValue).tag(t)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 6)

            Divider()

            switch tab {
            case .files:
                if let project = viewModel.project(for: session) {
                    FileBrowserView(
                        projectPath: project.path,
                        onAttach: onAttachFile
                    )
                } else {
                    VStack {
                        Spacer()
                        Text("No project linked")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }

            case .context:
                ContextInspectorView(
                    messages: viewModel.messages(for: session),
                    session: session
                )

            case .git:
                if let project = viewModel.project(for: session) {
                    GitPanelView(projectPath: project.path)
                } else {
                    VStack {
                        Spacer()
                        Text("No project linked")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
        }
    }
}
