//
//  SessionService.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

/// Service for managing Claude Code sessions
class SessionService {

    private let persistenceService: PersistenceService
    private var sessions: [Session] = []

    init(persistenceService: PersistenceService) {
        self.persistenceService = persistenceService
        sessions = persistenceService.loadSessions()
    }

    func getAllSessions() -> [Session] {
        return sessions
    }

    func createSession(name: String, project: Project?) -> Session {
        let session = Session(name: name, project: project)
        sessions.append(session)
        persistenceService.saveSessions(sessions)
        return session
    }

    func deleteSession(_ session: Session) {
        sessions.removeAll { $0.id == session.id }
        persistenceService.saveSessions(sessions)
        persistenceService.deleteSession(session)
    }

    func updateSession(_ session: Session) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
            persistenceService.saveSessions(sessions)
        }
    }
}
