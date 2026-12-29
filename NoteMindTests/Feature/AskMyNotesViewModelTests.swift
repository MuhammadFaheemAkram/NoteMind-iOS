//
//  AskMyNotesViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// Ask my notes, with a repository whose answers the test plays.
@MainActor
struct AskMyNotesViewModelTests {

    @MainActor
    private final class PlayedAnswers: AskRepository {
        typealias Continuation = AsyncThrowingStream<NotesAnswer, any Error>.Continuation

        private(set) var asked: [(question: String, history: [QuestionAndAnswer])] = []
        private(set) var ratings: [Rating?] = []
        private(set) var answers: [Continuation] = []
        private(set) var stopped = 0
        var rated: Result<Bool, any Error> = .success(true)

        func allow(_ isOn: Bool) async throws {}

        func ask(_ question: String, history: [QuestionAndAnswer]) -> AsyncThrowingStream<NotesAnswer, any Error> {
            asked.append((question, history))
            return AsyncThrowingStream { continuation in
                continuation.onTermination = { reason in
                    guard case .cancelled = reason else { return }
                    Task { @MainActor in self.stopped += 1 }
                }
                answers.append(continuation)
            }
        }

        func rate(answerID: String, _ rating: Rating?) async throws -> Bool {
            ratings.append(rating)
            return try rated.get()
        }
    }

    private let played = PlayedAnswers()
    private let settings = SettingsStore(defaults: TestFactory.defaults())

    private func make(isAllowed: Bool = true) -> AskMyNotesViewModel {
        settings.askMyNotes = isAllowed
        return AskMyNotesViewModel(
            askMyNotes: AskMyNotesUseCase(repository: played),
            rateAnswer: RateAnswerUseCase(repository: played),
            settings: settings
        )
    }

    /// Asks, and waits until the server has the question.
    private func ask(_ viewModel: AskMyNotesViewModel, _ question: String) async {
        let count = played.answers.count
        viewModel.question = question
        viewModel.ask()
        await waitUntil { played.answers.count == count + 1 }
    }

    private let laptop = NoteSource(number: 1, noteID: UUID(), title: "Laptop")

    private func answered(_ viewModel: AskMyNotesViewModel, _ question: String, id: String? = "0b6f") async {
        await ask(viewModel, question)
        played.answers.last?.yield(NotesAnswer(text: "32,000 [1]", sources: [laptop], id: id))
        played.answers.last?.finish()
        await waitUntil { viewModel.turns.last?.state == .done }
    }

    @Test("Without permission nothing is asked")
    func notAllowed() {
        let viewModel = make(isAllowed: false)
        viewModel.question = "Battery?"
        #expect(!viewModel.isAllowed && !viewModel.canAsk)
        viewModel.ask()
        #expect(played.asked.isEmpty)

        settings.askMyNotes = true
        #expect(viewModel.canAsk)
    }

    @Test("An answer grows, and ends with its sources")
    func answers() async {
        let viewModel = make()
        await ask(viewModel, " Battery? ")
        #expect(played.asked.first?.question == "Battery?")
        #expect(viewModel.question.isEmpty)
        #expect(viewModel.isAnswering)
        #expect(viewModel.turns.first?.answer.text == "")

        played.answers[0].yield(NotesAnswer(text: "32,000"))
        await waitUntil { viewModel.turns.first?.answer.text == "32,000" }
        #expect(viewModel.isAnswering)

        played.answers[0].yield(NotesAnswer(text: "32,000 [1]", sources: [laptop], id: "0b6f"))
        played.answers[0].finish()
        await waitUntil { !viewModel.isAnswering }
        #expect(viewModel.turns.first?.state == .done)
        #expect(viewModel.turns.first?.answer.sources == [laptop])
    }

    @Test("A broken answer keeps its text, and trying again takes its place")
    func fails() async {
        let viewModel = make()
        await ask(viewModel, "Battery?")
        played.answers[0].yield(NotesAnswer(text: "32"))
        played.answers[0].finish(throwing: ServerError.interrupted)
        await waitUntil { !viewModel.isAnswering }
        #expect(viewModel.turns.first?.state == .failed(ServerError.interrupted.message))
        #expect(viewModel.turns.first?.answer.text == "32")

        viewModel.retry()
        await waitUntil { played.asked.count == 2 }
        #expect(viewModel.turns.map(\.question) == ["Battery?"])
        #expect(viewModel.turns.first?.answer.text == "")
        #expect(played.asked[1].history.isEmpty)
    }

    @Test("Stop closes the connection, and late text changes nothing")
    func stop() async {
        let viewModel = make()
        await ask(viewModel, "Battery?")
        played.answers[0].yield(NotesAnswer(text: "32"))
        await waitUntil { viewModel.turns.first?.answer.text == "32" }

        viewModel.stop()
        #expect(viewModel.turns.first?.state == .stopped)
        #expect(await waitUntil { played.stopped == 1 })
        await settle()
        #expect(viewModel.turns.first?.state == .stopped)
    }

    @Test("A follow-up sends the last three whole answers, and no broken one")
    func followUp() async {
        let viewModel = make()
        for number in 1...4 { await answered(viewModel, "Question \(number)") }
        await ask(viewModel, "Broken")
        played.answers.last?.finish(throwing: ServerError.interrupted)
        await waitUntil { !viewModel.isAnswering }

        await ask(viewModel, "And online?")
        #expect(played.asked.last?.history.map(\.question) == ["Question 2", "Question 3", "Question 4"])

        viewModel.startAgain()
        #expect(viewModel.turns.isEmpty)
    }

    @Test("A thumb, the other thumb, and the same one again")
    func rates() async {
        let viewModel = make()
        await answered(viewModel, "Battery?")
        await viewModel.rate(0, .up)
        #expect(viewModel.turns[0].rating == .up)
        await viewModel.rate(0, .down)
        #expect(viewModel.turns[0].rating == .down)
        await viewModel.rate(0, .down)
        #expect(viewModel.turns[0].rating == nil)
        #expect(played.ratings == [.up, .down, nil])
    }

    @Test("A thumb that isn't saved goes back, and for a deleted answer the thumbs go away")
    func ratingFails() async {
        let viewModel = make()
        await answered(viewModel, "Battery?")
        played.rated = .failure(ServerError.noConnection)
        await viewModel.rate(0, .up)
        #expect(viewModel.turns[0].rating == nil)
        #expect(viewModel.errorMessage != nil)

        played.rated = .success(false)
        await viewModel.rate(0, .up)
        #expect(viewModel.turns[0].rating == nil)
        #expect(viewModel.turns[0].answer.id == nil)

        await viewModel.rate(0, .up)
        #expect(played.ratings.count == 2)
    }

    @Test("A question has at most 500 code points")
    func longQuestion() {
        let viewModel = make()
        viewModel.question = String(repeating: "👨‍👩‍👧", count: 200)
        #expect(viewModel.question.unicodeScalars.count == 500)
    }
}
