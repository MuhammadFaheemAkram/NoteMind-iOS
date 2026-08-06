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

    private func makeViewModel(
        noteID: UUID,
        repository: SwiftDataNoteRepository,
        ai: SwiftDataAIRepository,
        settings: SettingsStore = SettingsStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    ) -> NoteDetailViewModel {
        NoteDetailViewModel(
            noteID: noteID,
            observeNotes: ObserveNotesUseCase(repository: repository),
            deleteNote: DeleteNoteUseCase(repository: repository),
            observeSummary: ObserveSummaryUseCase(repository: ai),
            observeTasks: ObserveTasksUseCase(repository: ai),
            summarizeNote: SummarizeNoteUseCase(repository: ai, settings: settings),
            extractTasks: ExtractTasksUseCase(repository: ai),
            toggleTask: ToggleTaskUseCase(repository: ai)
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
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Standup", body: "Blockers", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            #expect(viewModel.state == .loaded(note))
        }
    }

    @Test("An edit made elsewhere refreshes the screen")
    func reflectsExternalEdits() async throws {
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Draft", body: "", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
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
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Doomed", body: "", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            try repository.deleteNote(id: note.id)
            await waitUntil { viewModel.state == .missing }

            #expect(viewModel.state == .missing)
        }
    }

    @Test("Opening an id that doesn't exist reports missing")
    func unknownIDIsMissing() async throws {
        let (repository, ai) = try TestFactory.makeAIStack()

        try await withStarted(makeViewModel(noteID: UUID(), repository: repository, ai: ai)) { viewModel in
            #expect(viewModel.state == .missing)
        }
    }

    @Test("Deleting from the detail screen removes the note")
    func deleteRemovesNote() async throws {
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Doomed", body: "", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            viewModel.delete()
            await waitUntil { viewModel.state == .missing }

            let remaining = try repository.note(id: note.id)
            #expect(remaining == nil)
        }
    }


    // MARK: - Assistant

    private let aiBody = """
    We agreed to ship the editor this week, because the editor is what users asked for.
    TODO: write the migration note for the schema change.
    The summarizer should run entirely on device, so the editor stays offline.
    """

    @Test("Summarize fills the panel and clears the running state")
    func summarizePopulatesPanel() async throws {
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Sprint planning", body: aiBody, tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            viewModel.perform(.summarize)
            await waitUntil { viewModel.summary != nil }

            #expect(viewModel.summary?.points.isEmpty == false)
            await waitUntil { viewModel.runningAction == nil }
            #expect(viewModel.runningAction == nil)
            #expect(viewModel.aiErrorMessage == nil)
        }
    }

    @Test("Extract Tasks fills the task list")
    func extractPopulatesTasks() async throws {
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Sprint planning", body: aiBody, tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            viewModel.perform(.extractTasks)
            await waitUntil { !viewModel.tasks.isEmpty }

            #expect(viewModel.tasks.map(\.text) == ["Write the migration note for the schema change"])
        }
    }

    @Test("Toggling a task flips it through the store")
    func togglesTask() async throws {
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Sprint planning", body: aiBody, tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            viewModel.perform(.extractTasks)
            await waitUntil { !viewModel.tasks.isEmpty }

            let taskID = try #require(viewModel.tasks.first?.id)
            viewModel.toggle(taskID: taskID)
            await waitUntil { viewModel.tasks.first?.isDone == true }

            #expect(viewModel.tasks.first?.isDone == true)
        }
    }

    @Test("Summarizing an empty note reports an error without wrecking the screen")
    func summarizeEmptyNoteSurfacesError() async throws {
        let (repository, ai) = try TestFactory.makeAIStack()
        let note = try repository.createNote(title: "Empty", body: "", tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            viewModel.perform(.summarize)
            await waitUntil { viewModel.aiErrorMessage != nil }

            #expect(viewModel.aiErrorMessage?.isEmpty == false)
            #expect(viewModel.summary == nil)
            // The note itself is still on screen.
            #expect(viewModel.state == .loaded(note))
        }
    }

    @Test("A second action is ignored while one is already running")
    func blocksConcurrentActions() async throws {
        let (repository, ai) = try TestFactory.makeAIStack(
            // A real delay keeps the first run in flight while the second is attempted.
            service: FakeAIService(streamer: Streamer(chunkDelay: .milliseconds(30)))
        )
        let note = try repository.createNote(title: "Sprint planning", body: aiBody, tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            viewModel.perform(.summarize)
            #expect(viewModel.runningAction == .summarize)

            viewModel.perform(.extractTasks)
            #expect(viewModel.runningAction == .summarize)

            await waitUntil { viewModel.runningAction == nil }
            #expect(viewModel.tasks.isEmpty)
        }
    }

    @Test("Cancelling a run clears the running state")
    func cancelClearsRunningAction() async throws {
        let (repository, ai) = try TestFactory.makeAIStack(
            service: FakeAIService(streamer: Streamer(chunkDelay: .milliseconds(30)))
        )
        let note = try repository.createNote(title: "Sprint planning", body: aiBody, tagIDs: [])

        try await withStarted(makeViewModel(noteID: note.id, repository: repository, ai: ai)) { viewModel in
            viewModel.perform(.summarize)
            #expect(viewModel.runningAction == .summarize)

            viewModel.cancelRunningAction()

            #expect(viewModel.runningAction == nil)
        }
    }
}
