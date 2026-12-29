//
//  AskMyNotesViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// One question on the screen, with its answer so far.
struct AskTurn: Identifiable, Equatable {

    enum State: Equatable {
        case answering
        case done
        case stopped
        case failed(String)
    }

    let id: Int
    let question: String
    var state = State.answering
    var answer = NotesAnswer(text: "")
    var rating: Rating?
}

@MainActor
@Observable
final class AskMyNotesViewModel {

    private(set) var turns: [AskTurn] = []
    /// Only for the thumbs. What goes wrong with an answer is in its turn.
    private(set) var errorMessage: String?

    var question = "" {
        didSet {
            let allowed = question.prefix(codePoints: AskMyNotesUseCase.maxQuestionLength)
            if question != allowed { question = allowed }
        }
    }

    /// The user has said that Google may read all notes.
    var isAllowed: Bool { settings.askMyNotes }

    var isAnswering: Bool { turns.last?.state == .answering }

    var canAsk: Bool { isAllowed && !question.isBlank && !isAnswering }

    private let askMyNotes: AskMyNotesUseCase
    private let rateAnswer: RateAnswerUseCase
    private let settings: SettingsStore

    private var answerTask: Task<Void, Never>?
    private var nextID = 0

    init(askMyNotes: AskMyNotesUseCase, rateAnswer: RateAnswerUseCase, settings: SettingsStore) {
        self.askMyNotes = askMyNotes
        self.rateAnswer = rateAnswer
        self.settings = settings
    }

    convenience init(environment: AppEnvironment) {
        self.init(
            askMyNotes: environment.askMyNotes,
            rateAnswer: environment.rateAnswer,
            settings: environment.settingsStore
        )
    }

    // MARK: - Asking

    func ask() {
        guard canAsk else { return }
        let text = question.trimmed
        question = ""
        answer(text)
    }

    /// Asks the last question again, in the same place.
    func retry() {
        guard let last = turns.last else { return }
        switch last.state {
        case .answering, .done: return
        case .stopped, .failed:
            turns.removeLast()
            answer(last.question)
        }
    }

    /// Closes the connection, and then the server stops the AI too.
    func stop() {
        guard isAnswering, let last = turns.last else { return }
        answerTask?.cancel()
        update(last.id) { $0.state = .stopped }
    }

    func startAgain() {
        answerTask?.cancel()
        turns = []
    }

    private func answer(_ question: String) {
        // Only whole answers. Half a sentence would confuse the AI.
        let history = turns.filter { $0.state == .done }
            .map { QuestionAndAnswer(question: $0.question, answer: $0.answer.text) }
        let id = nextID
        nextID += 1
        turns.append(AskTurn(id: id, question: question))

        answerTask = Task { [weak self, askMyNotes] in
            do {
                for try await answer in askMyNotes(question, history: history) {
                    // Without a screen, the way out of the loop closes the connection.
                    guard !Task.isCancelled, let self else { return }
                    self.update(id) { $0.answer = answer }
                }
                guard !Task.isCancelled else { return }
                self?.update(id) { $0.state = .done }
            } catch {
                guard !Task.isCancelled else { return }
                self?.update(id) { $0.state = .failed(error.localizedDescription) }
            }
        }
    }

    // MARK: - Rating

    /// The same thumb again takes the rating back.
    func rate(_ turnID: Int, _ rating: Rating) async {
        guard let turn = turns.first(where: { $0.id == turnID }), let answerID = turn.answer.id else { return }
        let new = turn.rating == rating ? nil : rating
        update(turnID) { $0.rating = new }
        do {
            guard try await !rateAnswer(answerID: answerID, new) else { return }
            // The answer is gone, so there is nothing left to rate.
            update(turnID) {
                $0.answer.id = nil
                $0.rating = nil
            }
        } catch {
            update(turnID) { $0.rating = turn.rating }
            errorMessage = error.localizedDescription
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func update(_ id: Int, _ change: (inout AskTurn) -> Void) {
        guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
        change(&turns[index])
    }
}
