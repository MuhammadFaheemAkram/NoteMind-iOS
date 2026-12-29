//
//  ChatRepositoryTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// The Ask path: streaming, persistence of both turns, and what a Stop leaves behind.
@MainActor
@Suite(.serialized)
struct ChatRepositoryTests {

    private let body = """
    We agreed to ship the editor this week, because the editor is what users asked for most.
    Marketing will publish a blog post about the release on Friday.
    Priya owns the migration note for the schema change.
    """

    private func makeNote(_ notes: SwiftDataNoteRepository) throws -> Note {
        try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
    }

    private func drain(_ stream: AIStream) async throws -> (chunks: [String], text: String) {
        var chunks: [String] = []
        for try await piece in stream {
            chunks.append(piece.text)
        }
        return (chunks, chunks.joined())
    }

    // MARK: - Streaming

    @Test("An answer arrives as multiple chunks that concatenate into the whole answer")
    func answerStreamsInChunks() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)

        let result = try await drain(ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero))

        #expect(result.chunks.count > 1)
        #expect(result.text.localizedStandardContains("editor"))
    }

    @Test("A question the note doesn't cover streams the not-found message", .enabled(if: LanguageAssets.areInstalled))
    func unansweredQuestionStreamsNotFound() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)

        let result = try await drain(ai.ask(note: note, question: "What is the Kubernetes budget?", chunkDelay: .zero))

        #expect(result.text == NoteQA.notFoundMessage)
    }

    // MARK: - Persistence

    @Test("Both turns are recorded, question first")
    func persistsBothTurns() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)

        let result = try await drain(ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero))

        let history = try ai.chatHistory(noteID: note.id)
        #expect(history.count == 2)
        #expect(history[0].role == .user)
        #expect(history[0].text == "When does the editor ship?")
        #expect(history[1].role == .assistant)
        #expect(history[1].text == result.text)
        #expect(history.allSatisfy { $0.noteID == note.id })
    }

    @Test("Turns accumulate across questions in order")
    func historyAccumulates() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)

        _ = try await drain(ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero))
        _ = try await drain(ai.ask(note: note, question: "Who owns the migration note?", chunkDelay: .zero))

        let history = try ai.chatHistory(noteID: note.id)
        #expect(history.count == 4)
        #expect(history.map(\.role) == [.user, .assistant, .user, .assistant])
        #expect(history[2].text == "Who owns the migration note?")
    }

    @Test("A note with no conversation has empty history")
    func emptyHistory() throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)

        #expect(try ai.chatHistory(noteID: note.id).isEmpty)
    }

    @Test("History for an unknown note is empty rather than an error")
    func historyForUnknownNote() throws {
        let (_, ai) = try TestFactory.makeAIStack()

        #expect(try ai.chatHistory(noteID: UUID()).isEmpty)
    }

    @Test("Conversations are scoped to their own note")
    func historyIsScopedPerNote() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let first = try notes.createNote(title: "One", body: body, tagIDs: [])
        let second = try notes.createNote(title: "Two", body: body, tagIDs: [])

        _ = try await drain(ai.ask(note: first, question: "When does the editor ship?", chunkDelay: .zero))

        #expect(try ai.chatHistory(noteID: first.id).count == 2)
        #expect(try ai.chatHistory(noteID: second.id).isEmpty)
    }

    // MARK: - Cancellation

    @Test("Stopping mid-answer ends the stream early")
    func cancellationStopsStream() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)

        var chunks: [String] = []
        for try await chunk in ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .milliseconds(20)) {
            chunks.append(chunk.text)
            if chunks.count == 2 { break } // `break` terminates the stream
        }

        #expect(chunks.count == 2)

        // The full answer is longer than what was taken.
        let full = try await drain(ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero))
        #expect(full.chunks.count > chunks.count)
    }

    @Test("A stopped answer still records the question and whatever was streamed")
    func cancellationPersistsPartialAnswer() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)

        var streamed = ""
        for try await chunk in ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .milliseconds(100)) {
            streamed += chunk.text
            if streamed.split(separator: " ").count >= 3 { break }
        }

        // The repository writes its turn after the loop unwinds, so give it a turn to land.
        await waitUntil { (try? ai.chatHistory(noteID: note.id).count) == 2 }

        let history = try ai.chatHistory(noteID: note.id)
        #expect(history.count == 2)
        #expect(history[0].role == .user)
        #expect(history[1].role == .assistant)
        // One more chunk can arrive between the last one that was read and the stop.
        #expect(history[1].text.hasPrefix(streamed))
        // Partial, not the whole answer.
        #expect(history[1].text.count < NoteQA().answer(to: "When does the editor ship?", in: body).count)
    }

    // MARK: - Clearing

    @Test("Clearing a conversation empties it without touching the note")
    func clearChat() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)
        _ = try await drain(ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero))

        try ai.clearChat(noteID: note.id)

        #expect(try ai.chatHistory(noteID: note.id).isEmpty)
        #expect(try notes.note(id: note.id)?.title == "Sprint planning")
    }

    @Test("Clearing an unknown note's conversation throws notFound")
    func clearChatForUnknownNoteThrows() throws {
        let (_, ai) = try TestFactory.makeAIStack()

        #expect(throws: AppError.notFound) { try ai.clearChat(noteID: UUID()) }
    }

    @Test("Clearing all AI history removes conversations too")
    func clearAIHistoryRemovesChat() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)
        _ = try await drain(ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero))
        _ = try await ai.summarize(note: note, maxPoints: 2)

        try ai.clearAIHistory()

        #expect(try ai.chatHistory(noteID: note.id).isEmpty)
    }

    @Test("Deleting a note cascades to its conversation")
    func deletingNoteRemovesChat() async throws {
        let (notes, ai) = try TestFactory.makeAIStack()
        let note = try makeNote(notes)
        _ = try await drain(ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero))

        try notes.deleteNote(id: note.id)

        #expect(try ai.chatHistory(noteID: note.id).isEmpty)
    }
}
