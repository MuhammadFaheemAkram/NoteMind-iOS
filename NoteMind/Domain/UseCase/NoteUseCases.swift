//
//  NoteUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

// Grouped in one file because each of these is a single call against the
// repository. They exist as named types so view models depend on an intent
// ("create a note") rather than on the storage API, and so Phase 3 can extend
// them — e.g. `DeleteNoteUseCase` will also drop the note's generated tasks —
// without touching a single view model.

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
    func callAsFunction(title: String, body: String, tagIDs: [UUID] = []) throws -> Note {
        try repository.createNote(title: title, body: body, tagIDs: tagIDs)
    }
}

@MainActor
struct UpdateNoteUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID, title: String, body: String, tagIDs: [UUID]) throws {
        try repository.updateNote(id: id, title: title, body: body, tagIDs: tagIDs)
    }
}

@MainActor
struct DeleteNoteUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID) throws {
        try repository.deleteNote(id: id)
    }
}
