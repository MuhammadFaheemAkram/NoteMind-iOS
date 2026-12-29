//
//  ServerAskRepository.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
final class ServerAskRepository: AskRepository {

    private static let maxAnswerLength = 10_000

    private let api: NoteMindAPI
    private let device: SwiftDataNoteRepository

    init(api: NoteMindAPI, device: SwiftDataNoteRepository) {
        self.api = api
        self.device = device
    }

    func allow(_ isOn: Bool) async throws {
        do {
            try await api.send(.put, "api/v1/me/ask-my-notes", body: AllowDTO(on: isOn))
        } catch let error as ServerError {
            throw error.withWords("Nothing has changed.")
        }
    }

    func ask(
        _ question: String,
        history: [QuestionAndAnswer]
    ) -> AsyncThrowingStream<NotesAnswer, any Error> {
        let turns = history.map {
            AskRequestDTO.TurnDTO(question: $0.question, answer: $0.answer.prefix(codePoints: Self.maxAnswerLength))
        }
        let request = AskRequestDTO(question: question, history: turns.isEmpty ? nil : turns)

        return AsyncThrowingStream { continuation in
            let task = Task {
                var found: [NoteSource] = []
                var text = ""
                do {
                    for try await event in api.stream("api/v1/ask", body: request) {
                        if let sources = event.sources {
                            found = sources.map {
                                NoteSource(
                                    number: $0.n,
                                    noteID: try? device.noteID(ofServerID: $0.localId),
                                    title: $0.title
                                )
                            }
                        }
                        text += event.delta ?? ""
                        guard !text.isBlank else { continue }
                        // Found is not used: only those that the text points to are its sources.
                        let numbers = NoteSource.numbers(in: text)
                        continuation.yield(NotesAnswer(
                            text: text,
                            sources: found.filter { numbers.contains($0.number) },
                            id: event.id
                        ))
                    }
                    try Task.checkCancellation()
                    if text.isBlank { throw ServerError.badAnswer }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func rate(answerID: String, _ rating: Rating?) async throws -> Bool {
        do {
            try await api.send(.post, "api/v1/ask/\(answerID)/rating", body: RatingDTO(rating: rating?.rawValue))
            return true
        } catch let error as ServerError where error.code == ServerError.notFound {
            return false
        }
    }
}
