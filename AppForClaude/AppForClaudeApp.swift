//
//  AppForClaudeApp.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import SwiftUI
import UserNotifications

@main
struct AppForClaudeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .preferredColorScheme(appState.colorScheme)
                .onAppear {
                    // Restore theme preference if set
                    if let raw = UserDefaults.standard.string(forKey: "appearance") {
                        switch raw {
                        case "light": appState.colorScheme = .light
                        case "dark": appState.colorScheme = .dark
                        default: appState.colorScheme = nil
                        }
                    }
                }
                .onChange(of: appState.colorScheme) {
                    let raw: String
                    switch appState.colorScheme {
                    case .light: raw = "light"
                    case .dark: raw = "dark"
                    case .some: raw = "system"
                    case nil: raw = "system"
                    }
                    UserDefaults.standard.set(raw, forKey: "appearance")
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1024, height: 700)

        // Multi-window: open a session in its own window (Phase 9).
        WindowGroup("Session", id: "session", for: UUID.self) { $sessionId in
            if let sessionId {
                SessionWindowView(sessionId: sessionId)
                    .environmentObject(appState)
                    .preferredColorScheme(appState.colorScheme)
            }
        }
        .defaultSize(width: 900, height: 650)

        .commands {
            AppCommands()
        }
    }
}

/// App delegate: sets up the notification center delegate so notifications
/// route through the app and can later be acted on.
class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    // Show the notification banner even if the app is frontmost.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

class AppState: ObservableObject {
    @Published var colorScheme: ColorScheme?
}
