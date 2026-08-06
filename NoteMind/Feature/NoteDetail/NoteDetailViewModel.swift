//
//  NoteDetailViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

enum NoteDetailState: Equatable {
    case loading
    case loaded(Note)
    /// The note was deleted while this screen was open.
    case missing
    case error(String)
}

@MainActor
@Observable
final class NoteDetailViewModel {

    private(set) var state: NoteDetailState = .loading

    let noteID: UUID

    private let observeNotes: ObserveNotesUseCase
    private let deleteNote: DeleteNoteUseCase

    init(noteID: UUID, observeNotes: ObserveNotesUseCase, deleteNote: DeleteNoteUseCase) {
        self.noteID = noteID
        self.observeNotes = observeNotes
        self.deleteNote = deleteNote
    }

    convenience init(environment: AppEnvironment, noteID: UUID) {
        self.init(
            noteID: noteID,
            observeNotes: environment.observeNotes,
            deleteNote: environment.deleteNote
        )
    }

    /// Reuses the list's stream instead of a one-shot fetch, so returning from the
    /// editor shows the edit immediately and a deletion elsewhere is noticed here.
    func start() async {
        for await notes in observeNotes() {
            if let note = notes.first(where: { $0.id == noteID }) {
                state = .loaded(note)
            } else {
                state = .missing
            }
        }
    }

    func delete() {
        do {
            try deleteNote(id: noteID)
        } catch {
            state = .error((error as? AppError)?.errorDescription ?? error.localizedDescription)
        }
    }
}
