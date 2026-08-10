//
//  TerminalView.swift
//  AppForClaude
//
//  Real interactive terminal backed by PTYService and TerminalScreen.
//  Renders shell output with ANSI colors and sends keystrokes to the PTY.
//

import SwiftUI
import AppKit

/// A real interactive terminal view backed by POSIX PTY.
struct TerminalView: View {
    let sessionId: UUID
    @ObservedObject var viewModel: ContentViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack(spacing: 8) {
                Label("Terminal", systemImage: "terminal")
                    .font(.subheadline)
                    .fontWeight(.medium)

                Spacer()

                HStack(spacing: 6) {
                    Circle()
                        .fill(viewModel.isPTYRunning(in: sessionId) ? Color.green : Color.secondary)
                        .frame(width: 6, height: 6)
                    Text(viewModel.isPTYRunning(in: sessionId) ? "Running" : "Stopped")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(viewModel.isPTYRunning(in: sessionId) ? "Terminal running" : "Terminal stopped")

                Button(action: { viewModel.sendToPTY("claude\n", in: sessionId) }) {
                    Label("Claude", systemImage: "sparkles")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.purple)
                .help("Launch Claude Code in this terminal")

                Button(action: { viewModel.restartPTY(for: sessionId) }) {
                    Label("Restart", systemImage: "arrow.clockwise")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Restart shell")

                Button(action: { viewModel.clearTerminalOutput(for: sessionId) }) {
                    Label("Clear", systemImage: "trash")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)

            Divider()

            // Terminal content
            TerminalTextView(
                attributedOutput: viewModel.terminalAttributedString(for: sessionId),
                plainText: viewModel.terminalOutputBySession[sessionId] ?? "",
                onInput: { text in
                    viewModel.sendToPTY(text, in: sessionId)
                },
                onInterrupt: {
                    viewModel.sendPTYInterrupt(for: sessionId)
                }
            )
            .accessibilityLabel("Terminal output")
        }
    }
}

/// NSViewRepresentable wrapper around a custom NSTextView for terminal rendering.
struct TerminalTextView: NSViewRepresentable {
    let attributedOutput: NSAttributedString
    let plainText: String
    var onInput: ((String) -> Void)
    var onInterrupt: (() -> Void)

    func makeCoordinator() -> Coordinator {
        Coordinator(onInput: onInput, onInterrupt: onInterrupt)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()

        let textView = TerminalNSTextView(frame: scrollView.bounds, textContainer: nil)
        textView.onInput = onInput
        textView.onInterrupt = onInterrupt

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor.textBackgroundColor

        textView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentView.leadingAnchor.constraint(equalTo: textView.leadingAnchor).isActive = true
        scrollView.contentView.trailingAnchor.constraint(equalTo: textView.trailingAnchor).isActive = true

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? TerminalNSTextView else { return }

        // Only update if text actually changed to avoid cursor jumps.
        let currentText = textView.string
        if currentText != plainText {
            let cursorWasAtEnd = textView.window?.firstResponder == textView &&
                textView.selectedRange.location >= currentText.count

            textView.textStorage?.setAttributedString(attributedOutput)

            // Auto-scroll to bottom if cursor was at the end.
            if cursorWasAtEnd || textView.window?.firstResponder != textView {
                let end = NSRange(location: attributedOutput.length, length: 0)
                textView.scrollRangeToVisible(end)
                textView.setSelectedRange(end)
            }
        }
    }

    class Coordinator {
        let onInput: (String) -> Void
        let onInterrupt: () -> Void

        init(onInput: @escaping (String) -> Void, onInterrupt: @escaping () -> Void) {
            self.onInput = onInput
            self.onInterrupt = onInterrupt
        }
    }
}

/// Custom NSTextView that captures keystrokes and sends them to the PTY.
class TerminalNSTextView: NSTextView {

    var onInput: ((String) -> Void)?
    var onInterrupt: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        isEditable = true
        isSelectable = true
        isRichText = true
        allowsUndo = false
        textContainerInset = NSSize(width: 8, height: 8)
        backgroundColor = NSColor.textBackgroundColor
        textColor = NSColor.labelColor
        insertionPointColor = NSColor.labelColor
        typingAttributes = [
            .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular),
            .foregroundColor: NSColor.labelColor
        ]

        // Disable automatic substitution so nothing gets rewritten mid-command.
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        smartInsertDeleteEnabled = false
    }

    override func keyDown(with event: NSEvent) {
        handleKeyDown(event)
    }

    /// Paste should send the clipboard text to the shell, not insert it locally.
    override func paste(_ sender: Any?) {
        if let text = NSPasteboard.general.string(forType: .string) {
            onInput?(text)
        }
    }

    private func handleKeyDown(_ event: NSEvent) {
        let chars = event.characters ?? ""
        let flags = event.modifierFlags

        // Command shortcuts (copy/paste/select all) go to the standard editor.
        if flags.contains(.command) {
            super.keyDown(with: event)
            return
        }

        // Ctrl+C → interrupt
        if flags.contains(.control) && chars == "c" {
            onInterrupt?()
            return
        }

        // Ctrl+D → EOF
        if flags.contains(.control) && chars == "d" {
            onInput?("\u{04}")
            return
        }

        // Ctrl+L → clear (send to shell)
        if flags.contains(.control) && chars == "l" {
            onInput?("\u{0C}")
            return
        }

        // Enter → newline
        if event.keyCode == 36 {
            onInput?("\r")
            return
        }

        // Backspace → delete
        if event.keyCode == 51 {
            onInput?("\u{7F}")
            return
        }

        // Tab
        if event.keyCode == 48 {
            onInput?("\t")
            return
        }

        // Arrow keys → ANSI escape sequences
        switch event.keyCode {
        case 126:
            onInput?("\u{1B}[A") // Up
            return
        case 125:
            onInput?("\u{1B}[B") // Down
            return
        case 124:
            onInput?("\u{1B}[C") // Right
            return
        case 123:
            onInput?("\u{1B}[D") // Left
            return
        case 119:
            onInput?("\u{1B}[H") // Home
            return
        case 115:
            onInput?("\u{1B}[F") // End
            return
        case 53:
            onInput?("\u{1B}[Z") // Shift+Tab (ESC [ Z)
            return
        default:
            break
        }

        // Function keys
        switch event.keyCode {
        case 96:
            onInput?("\u{1B}OP") // F1
            return
        case 97:
            onInput?("\u{1B}OQ") // F2
            return
        case 98:
            onInput?("\u{1B}OR") // F3
            return
        case 99:
            onInput?("\u{1B}OS") // F4
            return
        case 100:
            onInput?("\u{1B}[15~") // F5
            return
        case 101:
            onInput?("\u{1B}[17~") // F6
            return
        case 103:
            onInput?("\u{1B}[18~") // F7
            return
        case 109:
            onInput?("\u{1B}[19~") // F8
            return
        case 105:
            onInput?("\u{1B}[20~") // F9
            return
        case 107:
            onInput?("\u{1B}[21~") // F10
            return
        case 111:
            onInput?("\u{1B}[23~") // F11
            return
        case 104:
            onInput?("\u{1B}[24~") // F12
            return
        default:
            break
        }

        // Regular characters
        if !chars.isEmpty {
            onInput?(chars)
        }
    }
}
