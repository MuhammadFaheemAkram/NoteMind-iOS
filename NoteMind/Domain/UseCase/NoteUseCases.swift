//
//  NoteUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

// Grouped in one file because each of these is a single call against the repository.
// They exist as named types so view models depend on an intent ("create a note") rather
// than on the storage API, which leaves room to add behaviour behind the intent without
// touching a single view model.

@MainActor
struct ObserveNotesUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction() -> AsyncStream<[Note]> {
        repository.observeNotes()
    }
}

@MainActor
struct GetNoteUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID) throws -> Note? {
        try repository.note(id: id)
    }
}

@MainActor
struct CreateNoteUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    @discardableResult
    func callAsFunction(
        id: UUID = UUID(), title: String, body: String, tagIDs: [UUID] = [], transcript: String? = nil
    ) async throws -> Note {
        try await repository.createNote(
            id: id, title: title, body: body, tagIDs: tagIDs, transcript: transcript
        )
    }
}

@MainActor
struct UpdateNoteUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID, title: String, body: String, tagIDs: [UUID]) async throws {
        try await repository.updateNote(id: id, title: title, body: body, tagIDs: tagIDs)
    }
}

@MainActor
struct DeleteNoteUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID) async throws {
        try await repository.deleteNote(id: id)
    }
}
