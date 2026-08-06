//
//  GeneratedTaskUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

@MainActor
struct ObserveTasksUseCase {
    private let repository: any AIRepository

    init(repository: any AIRepository) {
        self.repository = repository
    }

    /// `nil` observes every task in the library; a value scopes it to one note.
    func callAsFunction(noteID: UUID? = nil) -> AsyncStream<[GeneratedTask]> {
        repository.observeTasks(noteID: noteID)
    }
}

@MainActor
struct ToggleTaskUseCase {
    private let repository: any AIRepository

    init(repository: any AIRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID) throws {
        try repository.toggleTask(id: id)
    }
}

@MainActor
struct DeleteTaskUseCase {
    private let repository: any AIRepository

    init(repository: any AIRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID) throws {
        try repository.deleteTask(id: id)
    }
}

@MainActor
struct ClearAIHistoryUseCase {
    private let repository: any AIRepository

    init(repository: any AIRepository) {
        self.repository = repository
    }

    func callAsFunction() throws {
        try repository.clearAIHistory()
    }
}
