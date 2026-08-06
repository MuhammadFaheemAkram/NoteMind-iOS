//
//  TasksViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
@Suite(.serialized)
struct TasksViewModelTests {

    private func makeViewModel(
        notes: SwiftDataNoteRepository,
        ai: SwiftDataAIRepository
    ) -> TasksViewModel {
        TasksViewModel(
            observeTasks: ObserveTasksUseCase(repository: ai),
            observeNotes: ObserveNotesUseCase(repository: notes),
            toggleTask: ToggleTaskUseCase(repository: ai),
            deleteTask: DeleteTaskUseCase(repository: ai)
        )
    }

    private func withStarted(
        _ viewModel: TasksViewModel,
        _ operation: (TasksViewModel) async throws -> Void
    ) async throws {
        let task = Task { await viewModel.start() }
        await waitUntil { viewModel.state != .loading }
        try await operation(viewModel)
        task.cancel()
    }

    @Test("An empty library lands on the empty state")
    func emptyLibrary() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            #expect(viewModel.state == .empty)
        }
    }

    @Test("A note with no extracted tasks contributes no group")
    func noteWithoutTasksIsSkipped() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        try notes.createNote(title: "Prose", body: "The team met to plan the release.", tagIDs: [])

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            #expect(viewModel.state == .empty)
        }
    }

    @Test("Tasks are grouped under the note they came from")
    func groupsTasksByNote() async throws {
        let clock = FixedClock()
        let (notes, ai) = try TestFactory.makeAIStack(clock: clock)
        let first = try notes.createNote(title: "One", body: "TODO: first thing", tagIDs: [])
        clock.advance(by: 60)
        let second = try notes.createNote(title: "Two", body: "TODO: second thing\nTODO: third thing", tagIDs: [])
        _ = try await ai.extractTasks(from: first)
        _ = try await ai.extractTasks(from: second)

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            guard case .loaded(let groups) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            // Newest-updated note first, matching the notes list.
            #expect(groups.map(\.note.title) == ["Two", "One"])
            #expect(groups[0].tasks.map(\.text) == ["Second thing", "Third thing"])
            #expect(groups[1].tasks.map(\.text) == ["First thing"])
        }
    }

    @Test("Each group reports its completion progress")
    func reportsProgress() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "One", body: "TODO: first thing\nTODO: second thing", tagIDs: [])
        let tasks = try await ai.extractTasks(from: note)
        try ai.toggleTask(id: tasks[0].id)

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            guard case .loaded(let groups) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(groups[0].completedCount == 1)
            #expect(groups[0].progressDescription == "1 of 2 done")
        }
    }

    @Test("Toggling a task updates the group through the store")
    func togglesTask() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "One", body: "TODO: first thing", tagIDs: [])
        let tasks = try await ai.extractTasks(from: note)

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            viewModel.toggle(taskID: tasks[0].id)
            await waitUntil {
                if case .loaded(let groups) = viewModel.state { return groups[0].completedCount == 1 }
                return false
            }

            guard case .loaded(let groups) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(groups[0].tasks[0].isDone)
        }
    }

    @Test("Deleting the last task in a group removes the group")
    func deletingLastTaskRemovesGroup() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "One", body: "TODO: first thing", tagIDs: [])
        let tasks = try await ai.extractTasks(from: note)

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            viewModel.delete(taskID: tasks[0].id)
            await waitUntil { viewModel.state == .empty }

            #expect(viewModel.state == .empty)
        }
    }

    @Test("A task extracted after start() appears without reloading")
    func reactsToNewTasks() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "One", body: "TODO: first thing", tagIDs: [])

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            #expect(viewModel.state == .empty)

            _ = try await ai.extractTasks(from: note)
            await waitUntil { viewModel.state != .empty }

            guard case .loaded(let groups) = viewModel.state else {
                Issue.record("Expected loaded state, got \(viewModel.state)")
                return
            }
            #expect(groups.count == 1)
        }
    }

    @Test("Deleting the source note removes its group")
    func deletingNoteRemovesGroup() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "One", body: "TODO: first thing", tagIDs: [])
        _ = try await ai.extractTasks(from: note)

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            try notes.deleteNote(id: note.id)
            await waitUntil { viewModel.state == .empty }

            #expect(viewModel.state == .empty)
        }
    }

    @Test("Deleting a task that's already gone surfaces an error")
    func deleteFailureShowsError() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()

        try await withStarted(makeViewModel(notes: notes, ai: ai)) { viewModel in
            viewModel.delete(taskID: UUID())

            guard case .error(let message) = viewModel.state else {
                Issue.record("Expected error state, got \(viewModel.state)")
                return
            }
            #expect(!message.isEmpty)
        }
    }
}
