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
    /// Instead of one task for each line of the pieces.
    var tasks: [FoundTask]?

    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream {
        AIStream { continuation in
            for piece in pieces { continuation.yield(AIPiece(text: piece, source: source)) }
            if !neverEnds { continuation.finish(throwing: error) }
        }
    }

    func findTasks(in note: Note, options: AIRunOptions) async throws -> FoundTasks {
        if let error { throw error }
        let found = tasks ?? pieces.joined().nonEmptyLines.map { FoundTask(text: $0) }
        return FoundTasks(tasks: found, source: found.isEmpty ? nil : source)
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

    /// Runs Extract Tasks again and again on one note, each time with other answers.
    private func extracting(
        _ body: String,
        _ test: (_ extract: (ScriptedAIService, AIEngine) async throws -> [GeneratedTask], SwiftDataAIRepository) async throws -> Void
    ) async throws {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let broadcaster = StoreChangeBroadcaster()
        let notes = SwiftDataNoteRepository(container: container, broadcaster: broadcaster, clock: FixedClock())
        let note = try notes.createNote(title: "", body: body, tagIDs: [])
        func repository(_ service: any AIService) -> SwiftDataAIRepository {
            SwiftDataAIRepository(container: container, service: service, broadcaster: broadcaster, clock: FixedClock())
        }
        try await test(
            { try await repository($0).extractTasks(from: note, engine: $1).tasks },
            repository(FakeAIService())
        )
    }

    private let api = FoundTask(
        text: "Get the API ready", quote: "Friday tak API ready karni hai", dueText: "Friday tak", dueDay: "2027-03-05"
    )

    @Test("Found again in other words, a ticked task is the same task, and still ticked")
    func sameTaskTwice() async throws {
        try await extracting("Friday tak API ready karni hai. Logo lena hai.") { extract, ai in
            let first = try await extract(ScriptedAIService(tasks: [api]), .server)
            #expect(first.first?.dueDay == "2027-03-05")
            try ai.toggleTask(id: first[0].id)

            let again = FoundTask(text: "API ready karni hai", quote: "API ready karni hai", dueText: "Friday")
            let second = try await extract(ScriptedAIService(tasks: [FoundTask(text: "Logo lena", quote: "Logo lena hai"), again]), .server)

            #expect(second.map(\.text) == ["Logo lena", "API ready karni hai"])
            #expect(second[1].id == first[0].id)
            #expect(second[1].isDone)
            // The newest answer counts, also when it has no exact day any more.
            #expect(second[1].dueLabel == "Due: Friday")
        }
    }

    @Test("The device finds a task again, but doesn't take its date away")
    func deviceKeepsDate() async throws {
        try await extracting("Friday tak API ready karni hai") { extract, _ in
            let first = try await extract(ScriptedAIService(tasks: [api]), .server)
            let line = ScriptedAIService(pieces: ["Friday tak API ready karni hai"], source: .onDevice)
            #expect(try await extract(line, .onDevice) == first)
        }
    }

    @Test("Without a connection the device finds less, and that removes nothing")
    func standIn() async throws {
        let body = "Friday tak API ready karni hai. TODO: call Ali"
        try await extracting(body) { extract, _ in
            _ = try await extract(ScriptedAIService(tasks: [api]), .server)
            let source = AnswerSource(engine: .onDevice, fallbackReason: .noConnection)
            let tasks = try await extract(ScriptedAIService(pieces: ["call Ali"], source: source), .server)
            #expect(Set(tasks.map(\.text)) == ["Get the API ready", "call Ali"])

            // Chosen by the user, the device has the last word.
            let chosen = try await extract(ScriptedAIService(pieces: ["call Ali"], source: .onDevice), .onDevice)
            #expect(chosen.map(\.text) == ["call Ali"])
        }
    }

    @Test("Nothing to do has no source")
    func noTasks() async throws {
        let (_, ai, note) = try makeStack(ScriptedAIService())
        let found = try await ai.extractTasks(from: note, engine: .server)
        #expect(found == TaskExtraction(tasks: [], source: nil))
    }
}
