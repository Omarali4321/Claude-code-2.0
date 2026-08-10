//
//  ProjectService.swift
//  AppForClaude
//
//  Created on 2026-08-10.
//

import Foundation

/// Service for managing projects
class ProjectService {

    private let persistenceService: PersistenceService
    private var projects: [Project] = []

    init(persistenceService: PersistenceService) {
        self.persistenceService = persistenceService
        projects = persistenceService.loadProjects()
    }

    func getAllProjects() -> [Project] {
        return projects
    }

    func createProject(name: String, path: String) -> Project {
        let project = Project(name: name, path: path)
        projects.append(project)
        persistenceService.saveProjects(projects)
        return project
    }

    func deleteProject(_ project: Project) {
        projects.removeAll { $0.id == project.id }
        persistenceService.saveProjects(projects)
    }

    func updateProject(_ project: Project) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
            persistenceService.saveProjects(projects)
        }
    }
}
