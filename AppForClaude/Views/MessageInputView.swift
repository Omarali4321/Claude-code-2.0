//
//  MessageInputView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

struct MessageInputView: View {
    @Binding var messageText: String
    let onSend: () -> Void
    @FocusState private var isInputFocused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            TextField("Message Claude...", text: $messageText, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...10)
                .focused($isInputFocused)
                .accessibilityLabel("Message Claude")
                .accessibilityHint("Type a message and press Return to send")
                .onSubmit {
                    if !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        onSend()
                    }
                }
                .padding(12)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            Button(action: onSend) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(messageText.isEmpty ? Color.secondary : Color.blue)
            }
            .buttonStyle(.plain)
            .disabled(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .keyboardShortcut(.return, modifiers: .command)
            .accessibilityLabel("Send message")
            .help("Send message (Cmd+Return)")
        }
        .padding()
        .background(.ultraThinMaterial)
        .onAppear {
            isInputFocused = true
        }
    }
}
