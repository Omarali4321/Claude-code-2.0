//
//  ContextProcessor.swift
//  AppForClaude
//
//  Estimates token usage and context size for a message history.  Used
//  to populate run metadata ("Completed in 12.4s · 1.2k in / 568 out")
//  when the backend does not report authoritative usage, and later to
//  power a context/usage inspector panel.
//

import Foundation

// MARK: - ContextUsage

struct ContextUsage {
    var inputTokens: Int  = 0
    var outputTokens: Int = 0
    var messageCount: Int = 0
    var characters: Int   = 0
}

// MARK: - ContextProcessor

protocol ContextProcessor {

    /// Estimate the number of tokens in an arbitrary text string.
    func estimatedTokens(for text: String) -> Int

    /// Compute an aggregate context summary for a conversation's message list.
    func usage(for messages: [Message]) -> ContextUsage
}

// MARK: - DefaultContextProcessor

/// Pragmatic heuristic: ~4 characters per token (covers English well
/// enough for UI display).  When the backend provides authoritative
/// usage (input_tokens / output_tokens) those values always take priority.
final class DefaultContextProcessor: ContextProcessor {

    func estimatedTokens(for text: String) -> Int {
        max(1, text.count / 4)
    }

    func usage(for messages: [Message]) -> ContextUsage {
        var usage = ContextUsage()
        usage.messageCount = messages.count

        for msg in messages {
            usage.characters += msg.content.count
            if let thinking = msg.thinkingContent { usage.characters += thinking.count }
            for tool in msg.toolUses {
                usage.characters += tool.input.count
                if let result = tool.result { usage.characters += result.count }
            }
        }

        usage.inputTokens = estimatedTokens(for: allText(messages))
        // outputTokens: count only assistant text (the reply, not the input).
        let assistantText = messages.filter { !$0.isUser }.map(\.content).joined()
        usage.outputTokens = estimatedTokens(for: assistantText)

        return usage
    }

    private func allText(_ messages: [Message]) -> String {
        messages.map(\.content).joined(separator: "\n")
    }
}
