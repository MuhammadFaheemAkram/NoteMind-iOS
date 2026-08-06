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
    @discardableResult
    func summarize(note: Note, maxPoints: Int) async throws -> NoteSummary

    /// Runs Extract Tasks and reconciles the result with what's already stored: tasks whose
    /// text still appears keep their `isDone`, tasks that no longer appear are removed.
    @discardableResult
    func extractTasks(from note: Note) async throws -> [GeneratedTask]

    func toggleTask(id: UUID) throws

    func deleteTask(id: UUID) throws

    // MARK: - Ask

    /// Streams a grounded answer chunk by chunk and records the exchange.
    ///
    /// The question is persisted before the first chunk, so a conversation reads correctly
    /// even if the answer is stopped part-way; whatever was streamed before a Stop is
    /// persisted as the assistant's turn, because that is what the user actually saw.
    ///
    /// Cancelling the consuming task ends the stream and the work behind it.
    func ask(note: Note, question: String, chunkDelay: Duration) -> AsyncStream<String>

    /// The note's conversation so far, oldest first.
    func chatHistory(noteID: UUID) throws -> [ChatMessage]

    func clearChat(noteID: UUID) throws

    /// Removes every summary, generated task and conversation in the library.
    func clearAIHistory() throws
}
