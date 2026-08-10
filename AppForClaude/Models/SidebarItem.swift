//
//  SidebarItem.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

enum SidebarItem: Hashable, Identifiable {
    case project(Project)
    case session(Session)
    case settings

    /// Stable identity for `.sheet(item:)` / `.confirmationDialog(presenting:)`.
    var id: String {
        switch self {
        case .project(let project): return "project-\(project.id.uuidString)"
        case .session(let session): return "session-\(session.id.uuidString)"
        case .settings: return "settings"
        }
    }
}
