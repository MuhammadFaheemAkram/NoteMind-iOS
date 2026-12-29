//
//  NoteEditorViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
@Suite(.serialized)
struct NoteEditorViewModelTests {

    private func makeViewModel(
        mode: NoteEditorViewModel.Mode,
        repository: SwiftDataNoteRepository
    ) -> NoteEditorViewModel {
        NoteEditorViewModel(
            mode: mode,
            getNote: GetNoteUseCase(repository: repository),
            createNote: CreateNoteUseCase(repository: repository),
            updateNote: UpdateNoteUseCase(repository: repository),
            observeTags: ObserveTagsUseCase(repository: repository),
            addTag: AddTagUseCase(repository: repository)
        )
    }

    /// The editor has no `.loading` state to wait on — `start()` loads the note
    /// synchronously and then streams tags — so settle the main actor instead.
    private func withStarted(
        _ viewModel: NoteEditorViewModel,
        _ operation: (NoteEditorViewModel) async throws -> Void
    ) async throws {
        let task = Task { await viewModel.start() }
        await settle()
        try await operation(viewModel)
        task.cancel()
    }

    // MARK: - Creating

    @Test("A blank new note can't be saved")
    func blankNoteCannotBeSaved() async throws {
        let repository = try TestFactory.makeRepository()
        let viewModel = makeViewModel(mode: .new, repository: repository)

        #expect(viewModel.canSave == false)

        await viewModel.save()
        #expect(viewModel.didSave == false)
    }

    @Test("A body with no title is still saveable")
    func bodyOnlyNoteIsSaveable() async throws {
        let repository = try TestFactory.makeRepository()
        let viewModel = makeViewModel(mode: .new, repository: repository)

        viewModel.body = "Remember to call the bank."

        #expect(viewModel.canSave)
    }

    @Test("Saving a new note writes it to the store and reports completion")
    func saveCreatesNote() async throws {
        let repository = try TestFactory.makeRepository()
        let viewModel = makeViewModel(mode: .new, repository: repository)
        viewModel.title = "Sprint planning"
        viewModel.body = "Ship the editor."

        await viewModel.save()

        #expect(viewModel.didSave)
        let probe = StreamProbe(repository.observeNotes())
        defer { probe.stop() }
        let notes = await probe.waitFor(count: 1)
        #expect(notes?.map(\.title) == ["Sprint planning"])
        #expect(notes?.first?.body == "Ship the editor.")
    }

    @Test("The screen title reflects the mode")
    func navigationTitleReflectsMode() async throws {
        let repository = try TestFactory.makeRepository()

        #expect(makeViewModel(mode: .new, repository: repository).navigationTitle == "New Note")
        #expect(makeViewModel(mode: .existing(noteID: UUID()), repository: repository).navigationTitle == "Edit Note")
    }

    // MARK: - Editing

    @Test("Opening an existing note preloads its title, body and tags")
    func loadsExistingNote() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let note = try repository.createNote(title: "Standup", body: "Blockers", tagIDs: [work.id])

        let viewModel = makeViewModel(mode: .existing(noteID: note.id), repository: repository)
        try await withStarted(viewModel) { viewModel in
            #expect(viewModel.title == "Standup")
            #expect(viewModel.body == "Blockers")
            #expect(viewModel.selectedTagIDs == [work.id])
        }
    }

    @Test("Saving an edit updates the existing note rather than creating a second one")
    func saveUpdatesExistingNote() async throws {
        let repository = try TestFactory.makeRepository()
        let note = try repository.createNote(title: "Draft", body: "First pass", tagIDs: [])

        let viewModel = makeViewModel(mode: .existing(noteID: note.id), repository: repository)
        try await withStarted(viewModel) { viewModel in
            viewModel.title = "Final"
            await viewModel.save()
        }

        let saved = try repository.note(id: note.id)
        #expect(saved?.title == "Final")
        let probe = StreamProbe(repository.observeNotes())
        defer { probe.stop() }
        let notes = await probe.waitFor(count: 1)
        #expect(notes?.count == 1)
    }

    @Test("Opening a note that no longer exists surfaces an error")
    func missingNoteSurfacesError() async throws {
        let repository = try TestFactory.makeRepository()

        let viewModel = makeViewModel(mode: .existing(noteID: UUID()), repository: repository)
        try await withStarted(viewModel) { viewModel in
            #expect(viewModel.errorMessage != nil)
        }
    }

    // MARK: - Tags

    @Test("Available tags stream in from the store")
    func observesAvailableTags() async throws {
        let repository = try TestFactory.makeRepository()
        try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        let viewModel = makeViewModel(mode: .new, repository: repository)
        try await withStarted(viewModel) { viewModel in
            #expect(viewModel.availableTags.map(\.name) == ["Work"])
        }
    }

    @Test("Toggling a tag selects then deselects it")
    func toggleTag() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let viewModel = makeViewModel(mode: .new, repository: repository)

        viewModel.toggleTag(work.id)
        #expect(viewModel.selectedTagIDs == [work.id])

        viewModel.toggleTag(work.id)
        #expect(viewModel.selectedTagIDs.isEmpty)
    }

    @Test("Adding a tag creates it, selects it and clears the field")
    func addAndSelectTag() async throws {
        let repository = try TestFactory.makeRepository()
        let viewModel = makeViewModel(mode: .new, repository: repository)

        viewModel.newTagName = "Ideas"
        viewModel.addAndSelectTag()

        #expect(viewModel.newTagName.isEmpty)
        #expect(viewModel.selectedTagIDs.count == 1)

        let probe = StreamProbe(repository.observeTags())
        defer { probe.stop() }
        let tags = await probe.waitFor(count: 1)
        #expect(tags?.map(\.name) == ["Ideas"])
    }

    @Test("Adding a tag that already exists selects the existing one, not a duplicate")
    func addingExistingTagDoesNotDuplicate() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let viewModel = makeViewModel(mode: .new, repository: repository)

        viewModel.newTagName = "work"
        viewModel.addAndSelectTag()

        #expect(viewModel.selectedTagIDs == [work.id])
        let probe = StreamProbe(repository.observeTags())
        defer { probe.stop() }
        let tags = await probe.waitFor(count: 1)
        #expect(tags?.count == 1)
    }

    @Test("A blank tag name is ignored")
    func blankTagNameIsIgnored() async throws {
        let repository = try TestFactory.makeRepository()
        let viewModel = makeViewModel(mode: .new, repository: repository)

        viewModel.newTagName = "   "
        viewModel.addAndSelectTag()

        #expect(viewModel.selectedTagIDs.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("Selected tags are written onto the saved note")
    func savedNoteCarriesSelectedTags() async throws {
        let repository = try TestFactory.makeRepository()
        let viewModel = makeViewModel(mode: .new, repository: repository)

        viewModel.title = "Tagged note"
        viewModel.newTagName = "Ideas"
        viewModel.addAndSelectTag()
        await viewModel.save()

        let probe = StreamProbe(repository.observeNotes())
        defer { probe.stop() }
        let notes = await probe.waitFor(count: 1)
        #expect(notes?.first?.tags.map(\.name) == ["Ideas"])
    }
}
