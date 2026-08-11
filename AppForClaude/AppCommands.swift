//
//  AppCommands.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI

/// Menu bar commands for the app. Provides File, View, Session, and Window menus
/// with keyboard shortcuts.
struct AppCommands: Commands {

    var body: some Commands {
        // File menu
        CommandGroup(replacing: .newItem) {
            Button("New Project...") {
                NotificationCenter.default.post(name: .newProject, object: nil)
            }
            .keyboardShortcut("n", modifiers: .command)

            Button("New Session") {
                NotificationCenter.default.post(name: .newSession, object: nil)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Divider()
        }

        // View menu
        CommandMenu("View") {
            Button("Command Palette") {
                NotificationCenter.default.post(name: .toggleCommandPalette, object: nil)
            }
            .keyboardShortcut("k", modifiers: .command)

            Divider()

            Button("Toggle Terminal") {
                NotificationCenter.default.post(name: .toggleTerminal, object: nil)
            }
            .keyboardShortcut("t", modifiers: .command)

            Button("Toggle Sidebar") {
                NotificationCenter.default.post(name: .toggleSidebar, object: nil)
            }
            .keyboardShortcut("s", modifiers: [.command, .option])

            Divider()

            Button("Refresh Git Status") {
                NotificationCenter.default.post(name: .gitRefreshRequested, object: nil)
            }
            .keyboardShortcut("r", modifiers: [.command, .option])
        }

        // Session menu
        CommandMenu("Session") {
            Button("Clear Conversation") {
                NotificationCenter.default.post(name: .clearConversation, object: nil)
            }
            .keyboardShortcut("k", modifiers: [.command, .shift])

            Divider()

            Button("Previous Session") {
                NotificationCenter.default.post(name: .previousSession, object: nil)
            }
            .keyboardShortcut("[", modifiers: .command)

            Button("Next Session") {
                NotificationCenter.default.post(name: .nextSession, object: nil)
            }
            .keyboardShortcut("]", modifiers: .command)

            Divider()

            Button("Focus Message Input") {
                NotificationCenter.default.post(name: .focusInput, object: nil)
            }
            .keyboardShortcut("l", modifiers: .command)
        }
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let newProject = Notification.Name("newProject")
    static let newSession = Notification.Name("newSession")
    static let toggleTerminal = Notification.Name("toggleTerminal")
    static let toggleSidebar = Notification.Name("toggleSidebar")
    static let clearConversation = Notification.Name("clearConversation")
    static let focusInput = Notification.Name("focusInput")
    static let previousSession = Notification.Name("previousSession")
    static let nextSession = Notification.Name("nextSession")
    static let gitRefreshRequested = Notification.Name("gitRefreshRequested")
    static let toggleCommandPalette = Notification.Name("toggleCommandPalette")
}
