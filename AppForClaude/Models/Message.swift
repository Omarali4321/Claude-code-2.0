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

    /// Run metadata — set on the final assistant message after completion.
    var completionDuration: TimeInterval?
    var inputTokens: Int?
    var outputTokens: Int?

    init(
        id: UUID = UUID(), content: String, isUser: Bool, timestamp: Date = Date(),
        thinkingContent: String? = nil, toolUses: [ToolUse] = [], attachments: [String] = [],
        completionDuration: TimeInterval? = nil, inputTokens: Int? = nil, outputTokens: Int? = nil
    ) {
        self.id = id
        self.content = content
        self.isUser = isUser
        self.timestamp = timestamp
        self.thinkingContent = thinkingContent
        self.toolUses = toolUses
        self.attachments = attachments
        self.completionDuration = completionDuration
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }

    enum CodingKeys: String, CodingKey {
        case id, content, isUser, timestamp, thinkingContent, toolUses, attachments,
             completionDuration, inputTokens, outputTokens
    }

    // Custom decoding so messages persisted before newer fields existed
    // still load — each field falls back to a sensible default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id                  = try c.decode(UUID.self, forKey: .id)
        content             = try c.decode(String.self, forKey: .content)
        isUser              = try c.decode(Bool.self, forKey: .isUser)
        timestamp           = try c.decode(Date.self, forKey: .timestamp)
        thinkingContent     = try c.decodeIfPresent(String.self, forKey: .thinkingContent)
        toolUses            = try c.decodeIfPresent([ToolUse].self, forKey: .toolUses) ?? []
        attachments         = try c.decodeIfPresent([String].self, forKey: .attachments) ?? []
        completionDuration  = try c.decodeIfPresent(TimeInterval.self, forKey: .completionDuration)
        inputTokens         = try c.decodeIfPresent(Int.self, forKey: .inputTokens)
        outputTokens        = try c.decodeIfPresent(Int.self, forKey: .outputTokens)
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
