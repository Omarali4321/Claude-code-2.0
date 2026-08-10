//
//  PersistenceService.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

/// Service for persisting projects, sessions, and messages to disk.
///
/// Uses JSON file storage in ~/.appforclaude/ directory structure:
/// - projects.json: Array of Project
/// - sessions.json: Array of Session
/// - messages/<session-uuid>.json: Array of Message per session
class PersistenceService {

    private let fileManager = FileManager.default
    private let baseDirectory: URL
    private let messagesDirectory: URL

    init() {
        let homeDirectory = fileManager.homeDirectoryForCurrentUser
        baseDirectory = homeDirectory.appendingPathComponent(".appforclaude")
        messagesDirectory = baseDirectory.appendingPathComponent("messages")

        // Create directories if they don't exist
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: messagesDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Projects

    func saveProjects(_ projects: [Project]) {
        let url = baseDirectory.appendingPathComponent("projects.json")

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            encoder.dateEncodingStrategy = .iso8601

            let data = try encoder.encode(projects)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("Failed to save projects: \(error)")
        }
    }

    func loadProjects() -> [Project] {
        let url = baseDirectory.appendingPathComponent("projects.json")

        guard fileManager.fileExists(atPath: url.path) else {
            return []
        }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601

            return try decoder.decode([Project].self, from: data)
        } catch {
            NSLog("Failed to load projects: \(error)")
            return []
        }
    }

    func deleteProject(_ project: Project) {
        // Projects are deleted by saving the updated array without this project
        // Called by ProjectService after removing from array
    }

    // MARK: - Sessions

    func saveSessions(_ sessions: [Session]) {
        let url = baseDirectory.appendingPathComponent("sessions.json")

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            encoder.dateEncodingStrategy = .iso8601

            let data = try encoder.encode(sessions)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("Failed to save sessions: \(error)")
        }
    }

    func loadSessions() -> [Session] {
        let url = baseDirectory.appendingPathComponent("sessions.json")

        guard fileManager.fileExists(atPath: url.path) else {
            return []
        }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601

            return try decoder.decode([Session].self, from: data)
        } catch {
            NSLog("Failed to load sessions: \(error)")
            return []
        }
    }

    func deleteSession(_ session: Session) {
        // Delete the messages file for this session
        let messagesFile = messagesDirectory.appendingPathComponent("\(session.id.uuidString).json")
        try? fileManager.removeItem(at: messagesFile)

        // Session itself is removed by SessionService saving updated array
    }

    // MARK: - Messages

    func saveMessages(_ messages: [Message], forSession sessionId: UUID) {
        let url = messagesDirectory.appendingPathComponent("\(sessionId.uuidString).json")

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            encoder.dateEncodingStrategy = .iso8601

            let data = try encoder.encode(messages)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("Failed to save messages for session \(sessionId): \(error)")
        }
    }

    func loadMessages(forSession sessionId: UUID) -> [Message] {
        let url = messagesDirectory.appendingPathComponent("\(sessionId.uuidString).json")

        guard fileManager.fileExists(atPath: url.path) else {
            return []
        }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601

            return try decoder.decode([Message].self, from: data)
        } catch {
            NSLog("Failed to load messages for session \(sessionId): \(error)")
            return []
        }
    }
}
