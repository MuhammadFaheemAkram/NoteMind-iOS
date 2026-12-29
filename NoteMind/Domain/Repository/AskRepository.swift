//
//  AskRepository.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// One question to all notes. Only the server can do this: the engine on the device can't search
/// by meaning.
@MainActor
protocol AskRepository {

    /// Lets the server send all notes to Google, or stops that. Stopping also deletes what was
    /// prepared and the saved questions, but no notes.
    func allow(_ isOn: Bool) async throws

    /// The answer so far, again and again as it grows. It ends normally only when it is complete.
    func ask(_ question: String, history: [QuestionAndAnswer]) -> AsyncThrowingStream<NotesAnswer, any Error>

    /// - Parameter rating: `nil` takes it back.
    /// - Returns: `false` when the answer is not on the server any more.
    func rate(answerID: String, _ rating: Rating?) async throws -> Bool
}
