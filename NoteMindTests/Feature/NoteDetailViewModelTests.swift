//
//  NoteDetailViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
@Suite(.serialized)
struct NoteDetailViewModelTests {

    private func makeViewModel(noteID: UUID, repository: SwiftDataNoteRepository) -> NoteDetailViewModel {
        NoteDetailViewModel(
            noteID: noteID,
            observeNotes: ObserveNotesUseCase(repository: repository),
            deleteNote: DeleteNoteUseCase(repository: repository)
        )
    }

    private func withStarted(
        _ viewModel: NoteDetailViewModel,
        _ operation: (NoteDetailViewModel) async throws -> Void
    ) async throws {
        let task = Task { await viewModel.start() }
        await waitUntil { viewModel.state != .loading }
        try await operation(viewModel)
        task.cancel()
    }

    @Test("The note is loaded from the stream")
    func loadsNote() async throws {
        let repository = try TestFactory.makeRepository()
        let note = try repository.createNote(title: "Standup", body: "Blockers", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository)) { viewModel in
            #expect(viewModel.state == .loaded(note))
        }
    }

    @Test("An edit made elsewhere refreshes the screen")
    func reflectsExternalEdits() async throws {
        let repository = try TestFactory.makeRepository()
        let note = try repository.createNote(title: "Draft", body: "", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository)) { viewModel in
            try repository.updateNote(id: note.id, title: "Final", body: "Done", tagIDs: [])
            await waitUntil { viewModel.state != .loaded(note) }

            guard case .loaded(let loaded) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(loaded.title == "Final")
            #expect(loaded.body == "Done")
        }
    }

    @Test("A note deleted while open reports as missing rather than showing stale content")
    func reportsMissingAfterDeletion() async throws {
        let repository = try TestFactory.makeRepository()
        let note = try repository.createNote(title: "Doomed", body: "", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository)) { viewModel in
            try repository.deleteNote(id: note.id)
            await waitUntil { viewModel.state == .missing }

            #expect(viewModel.state == .missing)
        }
    }

    @Test("Opening an id that doesn't exist reports missing")
    func unknownIDIsMissing() async throws {
        let repository = try TestFactory.makeRepository()

        try await withStarted(makeViewModel(noteID: UUID(), repository: repository)) { viewModel in
            #expect(viewModel.state == .missing)
        }
    }

    @Test("Deleting from the detail screen removes the note")
    func deleteRemovesNote() async throws {
        let repository = try TestFactory.makeRepository()
        let note = try repository.createNote(title: "Doomed", body: "", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository)) { viewModel in
            viewModel.delete()
            await waitUntil { viewModel.state == .missing }

            let remaining = try repository.note(id: note.id)
            #expect(remaining == nil)
        }
    }
}
