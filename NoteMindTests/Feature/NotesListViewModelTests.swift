//
//  NotesListViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// Drives the view model through the real repository so the reactive path — write,
/// broadcast, re-filter, new state — is covered end to end.
@MainActor
@Suite(.serialized)
struct NotesListViewModelTests {

    private func makeViewModel(repository: SwiftDataNoteRepository) -> NotesListViewModel {
        NotesListViewModel(
            observeNotes: ObserveNotesUseCase(repository: repository),
            observeTags: ObserveTagsUseCase(repository: repository),
            searchNotes: SearchNotesUseCase(),
            deleteNote: DeleteNoteUseCase(repository: repository)
        )
    }

    /// `start()` runs forever by design, so tests run it in a task, wait for the first
    /// emission to land, then cancel it once the assertions are done.
    private func withStartedViewModel(
        _ repository: SwiftDataNoteRepository,
        _ operation: (NotesListViewModel) async throws -> Void
    ) async throws {
        let viewModel = makeViewModel(repository: repository)
        let task = Task { await viewModel.start() }
        await waitUntil { viewModel.state != .loading }
        try await operation(viewModel)
        task.cancel()
    }

    @Test("An empty library lands on the empty state, not loading")
    func emptyLibraryShowsEmptyState() async throws {
        let repository = try TestFactory.makeRepository()

        try await withStartedViewModel(repository) { viewModel in
            #expect(viewModel.state == .empty)
            #expect(viewModel.isFiltering == false)
        }
    }

    @Test("Existing notes are loaded from the stream")
    func loadsNotes() async throws {
        let repository = try TestFactory.makeRepository()
        let note = try repository.createNote(title: "Sprint planning", body: "", tagIDs: [])

        try await withStartedViewModel(repository) { viewModel in
            #expect(viewModel.state == .loaded([note]))
        }
    }

    @Test("Tags from the store reach the filter row")
    func loadsTags() async throws {
        let repository = try TestFactory.makeRepository()
        try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        try await withStartedViewModel(repository) { viewModel in
            await waitUntil { !viewModel.tags.isEmpty }
            #expect(viewModel.tags.map(\.name) == ["Work"])
        }
    }

    @Test("Typing a query narrows the list")
    func queryFiltersList() async throws {
        let repository = try TestFactory.makeRepository()
        try repository.createNote(title: "Sprint planning", body: "", tagIDs: [])
        try repository.createNote(title: "Reading list", body: "", tagIDs: [])

        try await withStartedViewModel(repository) { viewModel in
            viewModel.query = "sprint"

            guard case .loaded(let notes) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(notes.map(\.title) == ["Sprint planning"])
            #expect(viewModel.isFiltering)
        }
    }

    @Test("A query that matches nothing yields the empty state while still filtering")
    func unmatchedQueryShowsEmptyState() async throws {
        let repository = try TestFactory.makeRepository()
        try repository.createNote(title: "Sprint planning", body: "", tagIDs: [])

        try await withStartedViewModel(repository) { viewModel in
            viewModel.query = "kubernetes"

            #expect(viewModel.state == .empty)
            #expect(viewModel.isFiltering)
        }
    }

    @Test("Selecting a tag filters, and selecting it again clears the filter")
    func tagSelectionToggles() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        try repository.createNote(title: "Tagged", body: "", tagIDs: [work.id])
        try repository.createNote(title: "Untagged", body: "", tagIDs: [])

        try await withStartedViewModel(repository) { viewModel in
            viewModel.selectTag(work.id)
            guard case .loaded(let filtered) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(filtered.map(\.title) == ["Tagged"])

            viewModel.selectTag(work.id)
            #expect(viewModel.selectedTagID == nil)
            guard case .loaded(let all) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(all.count == 2)
        }
    }

    @Test("Clearing filters restores the full list")
    func clearFiltersRestoresList() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        try repository.createNote(title: "Tagged", body: "", tagIDs: [work.id])
        try repository.createNote(title: "Untagged", body: "", tagIDs: [])

        try await withStartedViewModel(repository) { viewModel in
            viewModel.query = "tagged"
            viewModel.selectedTagID = work.id

            viewModel.clearFilters()

            #expect(viewModel.isFiltering == false)
            guard case .loaded(let notes) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(notes.count == 2)
        }
    }

    @Test("A note created after start() appears without reloading")
    func reactsToNewNotes() async throws {
        let repository = try TestFactory.makeRepository()

        try await withStartedViewModel(repository) { viewModel in
            #expect(viewModel.state == .empty)

            try repository.createNote(title: "Added later", body: "", tagIDs: [])
            await waitUntil { viewModel.state != .empty }

            guard case .loaded(let notes) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(notes.map(\.title) == ["Added later"])
        }
    }

    @Test("Deleting through the view model removes the row")
    func deleteRemovesNote() async throws {
        let repository = try TestFactory.makeRepository()
        let note = try repository.createNote(title: "Doomed", body: "", tagIDs: [])

        try await withStartedViewModel(repository) { viewModel in
            viewModel.delete(noteID: note.id)
            await waitUntil { viewModel.state == .empty }

            #expect(viewModel.state == .empty)
        }
    }

    @Test("Deleting a note that's already gone surfaces an error state")
    func deleteFailureShowsError() async throws {
        let repository = try TestFactory.makeRepository()

        try await withStartedViewModel(repository) { viewModel in
            viewModel.delete(noteID: UUID())

            guard case .error(let message) = viewModel.state else {
                Issue.record("Expected error state, got \(viewModel.state)")
                return
            }
            #expect(!message.isEmpty)
        }
    }
}
