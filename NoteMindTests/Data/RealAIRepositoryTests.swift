//
//  RealAIRepositoryTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import SwiftData
import Testing

@testable import NoteMind

/// An assistant whose answer and whose failure the test decides.
struct ScriptedAIService: AIService {
    var pieces: [String] = []
    var error: (any Error)?
    var source = AnswerSource.server
    /// Stays open after the pieces, like a server that is still thinking.
    var neverEnds = false

    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream {
        AIStream { continuation in
            for piece in pieces { continuation.yield(AIPiece(text: piece, source: source)) }
            if !neverEnds { continuation.finish(throwing: error) }
        }
    }
}

/// What is kept, and above all what is not, when the real AI answers.
@MainActor
@Suite(.serialized)
struct RealAIRepositoryTests {

    private func makeStack(
        _ service: any AIService
    ) throws -> (notes: SwiftDataNoteRepository, ai: SwiftDataAIRepository, note: Note) {
        let (notes, ai) = try TestFactory.makeAIStack(service: service)
        return (notes, ai, try notes.createNote(title: "Call", body: "Ship the editor.", tagIDs: []))
    }

    private let server = AIRunOptions(engine: .server)

    // MARK: - Ask

    @Test("An answer is kept with who gave it")
    func keepsSource() async throws {
        let (_, ai, note) = try makeStack(ScriptedAIService(pieces: ["Fri", "day."]))
        for try await _ in ai.ask(note: note, question: "When?", options: server) {}

        let history = try ai.chatHistory(noteID: note.id)
        #expect(history.map(\.text) == ["When?", "Friday."])
        #expect(history[1].source == .server)
    }

    @Test("A broken answer throws, and neither turn is kept")
    func brokenAnswer() async throws {
        let (_, ai, note) = try makeStack(ScriptedAIService(pieces: ["Fri"], error: ServerError.interrupted))

        var text = ""
        await #expect(throws: ServerError.interrupted) {
            for try await piece in ai.ask(note: note, question: "When?", options: server) { text += piece.text }
        }

        #expect(text == "Fri")
        #expect(try ai.chatHistory(noteID: note.id).isEmpty)
    }

    @Test("A stopped answer is kept, because the user saw it and chose to stop")
    func stoppedAnswer() async throws {
        let (_, ai, note) = try makeStack(ScriptedAIService(pieces: ["Fri"], neverEnds: true))
        for try await _ in ai.ask(note: note, question: "When?", options: server) { break }

        await waitUntil { (try? ai.chatHistory(noteID: note.id).count) == 2 }
        #expect(try ai.chatHistory(noteID: note.id).map(\.text) == ["When?", "Fri"])
    }

    // MARK: - Summarize

    @Test("A broken summary leaves the one before it alone")
    func brokenSummary() async throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let broadcaster = StoreChangeBroadcaster()
        func repository(_ service: any AIService) -> SwiftDataAIRepository {
            SwiftDataAIRepository(container: container, service: service, broadcaster: broadcaster, clock: FixedClock())
        }
        let notes = SwiftDataNoteRepository(container: container, broadcaster: broadcaster, clock: FixedClock())
        let note = try notes.createNote(title: "Call", body: "Ship the editor.", tagIDs: [])
        try await repository(ScriptedAIService(pieces: ["Good point"])).summarize(note: note, maxPoints: 3, engine: .server)

        let broken = repository(ScriptedAIService(pieces: ["Half a po"], error: ServerError.interrupted))
        await #expect(throws: ServerError.interrupted) {
            try await broken.summarize(note: note, maxPoints: 3, engine: .server)
        }

        let probe = StreamProbe(broken.observeSummary(noteID: note.id))
        defer { probe.stop() }
        let stored = await probe.waitFor(count: 1)
        #expect(stored??.points == ["Good point"])
        #expect(stored??.source == .server)
    }

    /// Cancelling ends a `for try await` loop without an error, so half a summary looks whole.
    @Test("A stopped summary is not saved as a finished one")
    func stoppedSummary() async throws {
        let (_, ai, note) = try makeStack(ScriptedAIService(pieces: ["Half a po"], neverEnds: true))
        let task = Task { try await ai.summarize(note: note, maxPoints: 3, engine: .server) }
        await settle()
        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
        let probe = StreamProbe(ai.observeSummary(noteID: note.id))
        defer { probe.stop() }
        #expect(await probe.waitFor(count: 1) == .some(nil))
    }

    // MARK: - Tasks

    @Test("The real AI words a task differently, and what was ticked stays")
    func keepsTicked() async throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let broadcaster = StoreChangeBroadcaster()
        let notes = SwiftDataNoteRepository(container: container, broadcaster: broadcaster, clock: FixedClock())
        let note = try notes.createNote(title: "Call", body: "Ship the editor.", tagIDs: [])
        func extract(_ lines: String) async throws -> [GeneratedTask] {
            try await SwiftDataAIRepository(
                container: container,
                service: ScriptedAIService(pieces: [lines]),
                broadcaster: broadcaster,
                clock: FixedClock()
            ).extractTasks(from: note, engine: .server).tasks
        }
        let first = try await extract("Ship the editor\nCall Bilal")
        try SwiftDataAIRepository(
            container: container, service: FakeAIService(), broadcaster: broadcaster
        ).toggleTask(id: first[0].id)

        let second = try await extract("Release the editor")

        #expect(Set(second.map(\.text)) == ["Ship the editor", "Release the editor"])
        #expect(second.first { $0.text == "Ship the editor" }?.isDone == true)
    }

    @Test("Nothing to do has no source")
    func noTasks() async throws {
        let (_, ai, note) = try makeStack(ScriptedAIService())
        let found = try await ai.extractTasks(from: note, engine: .server)
        #expect(found == TaskExtraction(tasks: [], source: nil))
    }
}
