//
//  Message.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

struct Message: Identifiable, Codable {
    let id: UUID
    var content: String
    var isUser: Bool
    var timestamp: Date
    var thinkingContent: String?
    var toolUses: [ToolUse]
    /// Absolute paths of files attached to this message.
    var attachments: [String]

    init(id: UUID = UUID(), content: String, isUser: Bool, timestamp: Date = Date(), thinkingContent: String? = nil, toolUses: [ToolUse] = [], attachments: [String] = []) {
        self.id = id
        self.content = content
        self.isUser = isUser
        self.timestamp = timestamp
        self.thinkingContent = thinkingContent
        self.toolUses = toolUses
        self.attachments = attachments
    }

    enum CodingKeys: String, CodingKey {
        case id, content, isUser, timestamp, thinkingContent, toolUses, attachments
    }

    // Custom decoding so messages persisted before `attachments` existed
    // still load (new field falls back to an empty array).
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        content = try container.decode(String.self, forKey: .content)
        isUser = try container.decode(Bool.self, forKey: .isUser)
        timestamp = try container.decode(Date.self, forKey: .timestamp)
        thinkingContent = try container.decodeIfPresent(String.self, forKey: .thinkingContent)
        toolUses = try container.decodeIfPresent([ToolUse].self, forKey: .toolUses) ?? []
        attachments = try container.decodeIfPresent([String].self, forKey: .attachments) ?? []
    }
}

struct ToolUse: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var input: String
    var result: String?
    var status: ToolUseStatus

    enum ToolUseStatus: String, Codable {
        case running
        case success
        case error
    }
}
