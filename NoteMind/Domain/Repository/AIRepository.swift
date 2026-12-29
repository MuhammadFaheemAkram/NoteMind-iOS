//
//  AIRepository.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Runs the assistant and persists what it produces.
///
/// The split of responsibility matters: `AIService` is stateless and knows only text,
/// while this repository owns the store, so nothing above it has to know that a summary is
/// a row or that a stream needs draining.
@MainActor
protocol AIRepository {

    /// Emits the note's current summary, and `nil` once there isn't one.
    func observeSummary(noteID: UUID) -> AsyncStream<NoteSummary?>

    /// Emits generated tasks — for one note, or for every note when `noteID` is `nil`.
    func observeTasks(noteID: UUID?) -> AsyncStream<[GeneratedTask]>

    /// Runs Summarize to completion and stores the result, replacing any previous summary.
    /// A failed or cancelled run stores nothing and leaves the previous summary alone.
    @discardableResult
    func summarize(note: Note, maxPoints: Int, engine: AIEngine) async throws -> NoteSummary

    /// Runs Extract Tasks and reconciles the result with what's already stored: tasks whose
    /// text still appears keep their `isDone`, tasks that no longer appear are removed.
    ///
    /// The real AI words the same task differently every time, so with it a ticked task is
    /// kept even when its text doesn't appear again.
    @discardableResult
    func extractTasks(from note: Note, engine: AIEngine) async throws -> TaskExtraction

    func toggleTask(id: UUID) throws

    func deleteTask(id: UUID) throws

    // MARK: - Ask

    /// Streams a grounded answer chunk by chunk and records the exchange.
    ///
    /// The question is persisted before the first chunk, so a conversation reads correctly
    /// even if the answer is stopped part-way; whatever was streamed before a Stop is
    /// persisted as the assistant's turn, because that is what the user actually saw.
    ///
    /// When the answer breaks off by itself, the stream throws and neither turn is kept: half
    /// an answer must not look like a finished one the next time the conversation is opened.
    ///
    /// Cancelling the consuming task ends the stream and the work behind it.
    func ask(note: Note, question: String, options: AIRunOptions) -> AIStream

    /// The note's conversation so far, oldest first.
    func chatHistory(noteID: UUID) throws -> [ChatMessage]

    func clearChat(noteID: UUID) throws

    /// Removes every summary, generated task and conversation in the library.
    func clearAIHistory() throws
}

/// What a run of Extract Tasks left behind.
struct TaskExtraction: Sendable, Equatable {
    /// All tasks of the note, in note order.
    let tasks: [GeneratedTask]
    /// `nil` when nothing was found: then there was no answer to have a source.
    let source: AnswerSource?
}

extension AIRepository {

    /// The device's own engine, for callers that don't offer a choice.
    @discardableResult
    func summarize(note: Note, maxPoints: Int) async throws -> NoteSummary {
        try await summarize(note: note, maxPoints: maxPoints, engine: .onDevice)
    }

    @discardableResult
    func extractTasks(from note: Note) async throws -> [GeneratedTask] {
        try await extractTasks(from: note, engine: .onDevice).tasks
    }

    func ask(note: Note, question: String, chunkDelay: Duration) -> AIStream {
        ask(note: note, question: question, options: AIRunOptions(chunkDelay: chunkDelay))
    }
}
