//
//  TerminalPanelView.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import AppKit
import SwiftUI

struct TerminalPanelView: View {
    @Binding var output: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("Terminal", systemImage: "terminal")
                    .font(.subheadline)
                    .fontWeight(.medium)

                Spacer()

                Button(action: { output = "" }) {
                    Label("Clear", systemImage: "trash")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    Text(output.isEmpty ? "Tool output will appear here…" : output)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .id("bottom")
                }
                .onChange(of: output) {
                    // Auto-scroll to the newest output.
                    withAnimation {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
    }
}
