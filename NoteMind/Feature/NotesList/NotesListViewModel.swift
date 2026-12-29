//
//  NotesListViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Every state the notes list can be in. Making them explicit (conventions §3.7)
/// means the view has no `if notes.isEmpty && !isLoading && error == nil` guesswork.
enum NotesState: Equatable {
    case loading
    case empty
    case loaded([Note])
    case error(String)
}

@MainActor
@Observable
final class NotesListViewModel {

    private(set) var state: NotesState = .loading
    private(set) var tags: [Tag] = []

    /// A note that could not be deleted. Not a `state`, because the notes are still there to
    /// read.
    private(set) var errorMessage: String?

    /// Set by the search field; re-filters the already-loaded notes on every keystroke.
    /// No debounce: filtering an in-memory array costs nothing, and a delay here would
    /// only make typing feel laggy.
    var query: String = "" {
        didSet { applyFilters() }
    }

    var selectedTagID: UUID? {
        didSet { applyFilters() }
    }

    /// Drives which empty-state copy the view shows — "write your first note" is wrong
    /// when the library is full but the filters exclude everything.
    var isFiltering: Bool {
        !query.trimmed.isEmpty || selectedTagID != nil
    }

    private var allNotes: [Note] = []

    private let observeNotes: ObserveNotesUseCase
    private let observeTags: ObserveTagsUseCase
    private let searchNotes: SearchNotesUseCase
    private let deleteNote: DeleteNoteUseCase

    init(
        observeNotes: ObserveNotesUseCase,
        observeTags: ObserveTagsUseCase,
        searchNotes: SearchNotesUseCase,
        deleteNote: DeleteNoteUseCase
    ) {
        self.observeNotes = observeNotes
        self.observeTags = observeTags
        self.searchNotes = searchNotes
        self.deleteNote = deleteNote
    }

    convenience init(environment: AppEnvironment) {
        self.init(
            observeNotes: environment.observeNotes,
            observeTags: environment.observeTags,
            searchNotes: environment.searchNotes,
            deleteNote: environment.deleteNote
        )
    }

    /// Consumes both repository streams for as long as the view is on screen. The
    /// caller is `.task {}`, so SwiftUI cancels this when the view disappears, which
    /// ends the `for await` loop and tears down the tag task with it.
    func start() async {
        let tagsTask = Task { [weak self] in
            guard let self else { return }
            for await tags in self.observeTags() {
                self.tags = tags
            }
        }
        defer { tagsTask.cancel() }

        for await notes in observeNotes() {
            allNotes = notes
            applyFilters()
        }
    }

    func delete(noteID: UUID) async {
        do {
            try await deleteNote(id: noteID)
        } catch {
            errorMessage = message(for: error)
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    func selectTag(_ tagID: UUID?) {
        // Tapping the active tag clears the filter, which is what a chip-toggle implies.
        selectedTagID = (selectedTagID == tagID) ? nil : tagID
    }

    func clearFilters() {
        query = ""
        selectedTagID = nil
    }

    private func applyFilters() {
        // A tag that no longer exists shouldn't leave the list stuck showing nothing.
        if let selectedTagID, !tags.contains(where: { $0.id == selectedTagID }), !tags.isEmpty {
            self.selectedTagID = nil
            return
        }

        let results = searchNotes(notes: allNotes, query: query, tagID: selectedTagID)
        state = results.isEmpty ? .empty : .loaded(results)
    }

    private func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
