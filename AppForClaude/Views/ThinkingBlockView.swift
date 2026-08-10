//
//  ThinkingBlockView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

/// Collapsible display of Claude's internal reasoning. Collapsed by default,
/// expandable by clicking the disclosure header.
struct ThinkingBlockView: View {
    let content: String

    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            Text(content)
                .font(.callout)
                .italic()
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "brain.head.profile")
                    .foregroundStyle(.purple)
                Text("Thinking")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                Text("\(content.count) characters")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .disclosureGroupStyle(.automatic)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.purple.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.purple.opacity(0.15))
        )
    }
}

#Preview {
    ThinkingBlockView(content: "The user asked for a function. I should define it, handle the edge case where the input is empty, and return a sensible default.")
        .padding()
        .frame(width: 400)
}
