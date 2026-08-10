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

    init(id: UUID = UUID(), content: String, isUser: Bool, timestamp: Date = Date(), thinkingContent: String? = nil, toolUses: [ToolUse] = []) {
        self.id = id
        self.content = content
        self.isUser = isUser
        self.timestamp = timestamp
        self.thinkingContent = thinkingContent
        self.toolUses = toolUses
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
