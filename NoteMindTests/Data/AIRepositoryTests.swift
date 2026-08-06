//
//  AIRepositoryTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// The AI repository against a real in-memory store and the real engine, sharing one
/// broadcaster with the note repository — the same wiring the app builds.
@MainActor
@Suite(.serialized)
struct AIRepositoryTests {

    private let body = """
    We agreed to ship the editor this week, because the editor is what users asked for.
    TODO: write the migration note for the schema change.
    - [ ] Ask design about the empty state copy
    The summarizer should run entirely on device, so the editor stays offline.
    """

    // MARK: - Summarize

    @Test("Summarizing stores points against the note")
    func summarizePersists() async throws {
        let clock = FixedClock()
        let (notes, ai) = try TestFactory.makeAIStack(clock: clock)
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])

        let summary = try await ai.summarize(note: note, maxPoints: 3)

        #expect(summary.noteID == note.id)
        #expect(!summary.points.isEmpty)
        #expect(summary.points.count <= 3)
        #expect(summary.generatedAt == clock.now)
    }

    @Test("Re-summarizing replaces the previous summary rather than adding one")
    func summarizeReplaces() async throws {
        let clock = FixedClock()
        let (notes, ai) = try TestFactory.makeAIStack(clock: clock)
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])

        _ = try await ai.summarize(note: note, maxPoints: 4)
        clock.advance(by: 300)
        let second = try await ai.summarize(note: note, maxPoints: 2)

        let probe = StreamProbe(ai.observeSummary(noteID: note.id))
        defer { probe.stop() }
        let stored = await probe.waitFor(count: 1)

        #expect(stored??.points == second.points)
        #expect(stored??.points.count == 2)
        #expect(stored??.generatedAt == clock.now)
    }

    @Test("Summarizing a note with no usable text throws instead of storing nothing")
    func summarizeEmptyBodyThrows() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Empty", body: "", tagIDs: [])

        await #expect(throws: AppError.self) {
            try await ai.summarize(note: note, maxPoints: 3)
        }
    }

    @Test("Summarizing a note that no longer exists throws notFound")
    func summarizeMissingNoteThrows() async throws {
        let (_, ai) = try TestFactory.makeAIStack()
        let ghost = TestFactory.note(title: "Ghost", body: body)

        await #expect(throws: AppError.notFound) {
            try await ai.summarize(note: ghost, maxPoints: 3)
        }
    }

    @Test("A note with no summary observes nil")
    func observesNilSummary() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])

        let probe = StreamProbe(ai.observeSummary(noteID: note.id))
        defer { probe.stop() }

        let value = await probe.waitFor(count: 1)
        #expect(value == .some(nil))
    }

    @Test("The summary stream re-emits after a run")
    func summaryStreamReactsToRun() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])

        let probe = StreamProbe(ai.observeSummary(noteID: note.id))
        defer { probe.stop() }
        _ = await probe.waitFor(count: 1)

        _ = try await ai.summarize(note: note, maxPoints: 3)

        let updated = await probe.waitFor(count: 2)
        #expect(updated??.points.isEmpty == false)
    }

    // MARK: - Extract tasks

    @Test("Extraction stores the note's action items")
    func extractPersistsTasks() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])

        let tasks = try await ai.extractTasks(from: note)

        #expect(tasks.map(\.text) == [
            "Write the migration note for the schema change",
            "Ask design about the empty state copy"
        ])
        #expect(tasks.allSatisfy { $0.noteID == note.id })
        #expect(tasks.allSatisfy { !$0.isDone })
    }

    @Test("A note with no action items extracts to an empty list, not an error")
    func extractWithNoTasksIsEmpty() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Prose", body: "The team met to plan the release. Attendance was good.", tagIDs: [])

        let tasks = try await ai.extractTasks(from: note)

        #expect(tasks.isEmpty)
    }

    @Test("Tasks keep the order they appear in the note, even after a re-run reorders them")
    func tasksFollowNoteOrder() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(
            title: "Ordered",
            body: "TODO: first\nTODO: second\nTODO: third",
            tagIDs: []
        )

        let first = try await ai.extractTasks(from: note)
        #expect(first.map(\.text) == ["First", "Second", "Third"])

        // Same three items, different order in the source text.
        try notes.updateNote(id: note.id, title: "Ordered", body: "TODO: third\nTODO: first\nTODO: second", tagIDs: [])
        let reordered = try #require(try notes.note(id: note.id))
        let second = try await ai.extractTasks(from: reordered)

        #expect(second.map(\.text) == ["Third", "First", "Second"])
        // Reordering must not create new rows.
        #expect(Set(second.map(\.id)) == Set(first.map(\.id)))
    }

    @Test("Re-extracting keeps the done state of tasks that are still there")
    func extractPreservesDoneState() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let first = try await ai.extractTasks(from: note)
        try ai.toggleTask(id: first[0].id)

        let second = try await ai.extractTasks(from: note)

        #expect(second.count == first.count)
        #expect(second.first { $0.text == first[0].text }?.isDone == true)
        #expect(second.first { $0.text == first[0].text }?.id == first[0].id)
    }

    @Test("Re-extracting drops tasks whose text is gone from the note")
    func extractDropsStaleTasks() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        _ = try await ai.extractTasks(from: note)

        try notes.updateNote(id: note.id, title: "Sprint planning", body: "TODO: only this one remains", tagIDs: [])
        let updated = try #require(try notes.note(id: note.id))
        let tasks = try await ai.extractTasks(from: updated)

        #expect(tasks.map(\.text) == ["Only this one remains"])
    }

    // MARK: - Editing tasks

    @Test("Toggling flips done and back")
    func toggleTask() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let tasks = try await ai.extractTasks(from: note)

        try ai.toggleTask(id: tasks[0].id)
        let probe = StreamProbe(ai.observeTasks(noteID: note.id))
        defer { probe.stop() }
        let afterToggle = await probe.waitFor(count: 1)
        #expect(afterToggle?.first?.isDone == true)

        try ai.toggleTask(id: tasks[0].id)
        let afterUntoggle = await probe.waitFor(count: 2)
        #expect(afterUntoggle?.first?.isDone == false)
    }

    @Test("Deleting removes a single task")
    func deleteTask() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let tasks = try await ai.extractTasks(from: note)

        try ai.deleteTask(id: tasks[0].id)

        let probe = StreamProbe(ai.observeTasks(noteID: note.id))
        defer { probe.stop() }
        let remaining = await probe.waitFor(count: 1)
        #expect(remaining?.count == tasks.count - 1)
        #expect(remaining?.contains { $0.id == tasks[0].id } == false)
    }

    @Test("Toggling or deleting an unknown task throws notFound")
    func editingUnknownTaskThrows() throws {
        let (_, ai) = try TestFactory.makeAIStack()

        #expect(throws: AppError.notFound) { try ai.toggleTask(id: UUID()) }
        #expect(throws: AppError.notFound) { try ai.deleteTask(id: UUID()) }
    }

    // MARK: - Scoping and cascade

    @Test("Observing with no note id returns tasks from every note")
    func observesTasksAcrossNotes() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let first = try notes.createNote(title: "One", body: "TODO: first thing", tagIDs: [])
        let second = try notes.createNote(title: "Two", body: "TODO: second thing", tagIDs: [])
        _ = try await ai.extractTasks(from: first)
        _ = try await ai.extractTasks(from: second)

        let all = StreamProbe(ai.observeTasks(noteID: nil))
        let scoped = StreamProbe(ai.observeTasks(noteID: first.id))
        defer {
            all.stop()
            scoped.stop()
        }

        #expect(await all.waitFor(count: 1)?.count == 2)
        #expect(await scoped.waitFor(count: 1)?.map(\.text) == ["First thing"])
    }

    @Test("Deleting a note cascades to its summary and tasks, and republishes")
    func deletingNoteCascades() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        _ = try await ai.summarize(note: note, maxPoints: 3)
        _ = try await ai.extractTasks(from: note)

        let taskProbe = StreamProbe(ai.observeTasks(noteID: nil))
        let summaryProbe = StreamProbe(ai.observeSummary(noteID: note.id))
        defer {
            taskProbe.stop()
            summaryProbe.stop()
        }
        #expect(await taskProbe.waitFor(count: 1)?.isEmpty == false)

        // The delete goes through the *note* repository — the shared broadcaster is what
        // makes the AI repository notice.
        try notes.deleteNote(id: note.id)

        #expect(await taskProbe.waitFor(count: 2)?.isEmpty == true)
        #expect(await summaryProbe.waitFor(count: 2) == .some(nil))
    }

    @Test("Clearing AI history removes summaries and tasks but keeps the notes")
    func clearAIHistory() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        _ = try await ai.summarize(note: note, maxPoints: 3)
        _ = try await ai.extractTasks(from: note)

        try ai.clearAIHistory()

        let taskProbe = StreamProbe(ai.observeTasks(noteID: nil))
        let summaryProbe = StreamProbe(ai.observeSummary(noteID: note.id))
        defer {
            taskProbe.stop()
            summaryProbe.stop()
        }
        #expect(await taskProbe.waitFor(count: 1)?.isEmpty == true)
        #expect(await summaryProbe.waitFor(count: 1) == .some(nil))

        let survivingNote = try notes.note(id: note.id)
        #expect(survivingNote?.title == "Sprint planning")
    }
}
