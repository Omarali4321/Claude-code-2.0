//
//  Session.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

struct Session: Identifiable, Hashable, Codable {
    let id: UUID
    var name: String
    var projectId: UUID?  // Store project ID for encoding
    var createdAt: Date
    var claudeSessionId: String?  // Claude Code's real session_id for --resume

    // Computed property for project reference (not persisted)
    var project: Project? {
        get { nil }  // Will be resolved by ContentViewModel after loading
        set { projectId = newValue?.id }
    }

    init(id: UUID = UUID(), name: String, project: Project? = nil, createdAt: Date = Date(), claudeSessionId: String? = nil) {
        self.id = id
        self.name = name
        self.projectId = project?.id
        self.createdAt = createdAt
        self.claudeSessionId = claudeSessionId
    }

    // Custom coding to handle project reference
    enum CodingKeys: String, CodingKey {
        case id, name, projectId, createdAt, claudeSessionId
    }
}
