//
//  TypingIndicatorView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

/// Animated "Claude is typing…" row shown while waiting for the first chunk
/// of a streaming response.
struct TypingIndicatorView: View {
    @State private var animating = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles.square.filled.on.square")
                .font(.title2)
                .foregroundStyle(.purple)

            VStack(alignment: .leading, spacing: 8) {
                Text("Claude")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .frame(width: 6, height: 6)
                            .foregroundStyle(.secondary)
                            .opacity(animating ? 1.0 : 0.3)
                            .animation(
                                .easeInOut(duration: 0.6)
                                    .repeatForever(autoreverses: true)
                                    .delay(Double(index) * 0.2),
                                value: animating
                            )
                    }
                }
            }

            Spacer(minLength: 40)
        }
        .padding(.horizontal)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Claude is typing")
        .onAppear { animating = true }
    }
}
