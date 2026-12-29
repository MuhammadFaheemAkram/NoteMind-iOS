//
//  AskMyNotesUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
struct AskMyNotesUseCase {

    static let maxQuestionLength = 500
    private static let maxTurns = 3

    private let repository: any AskRepository

    init(repository: any AskRepository) {
        self.repository = repository
    }

    func callAsFunction(
        _ question: String,
        history: [QuestionAndAnswer]
    ) -> AsyncThrowingStream<NotesAnswer, any Error> {
        repository.ask(question.trimmed, history: history.suffix(Self.maxTurns))
    }
}

@MainActor
struct RateAnswerUseCase {
    private let repository: any AskRepository

    init(repository: any AskRepository) {
        self.repository = repository
    }

    func callAsFunction(answerID: String, _ rating: Rating?) async throws -> Bool {
        try await repository.rate(answerID: answerID, rating)
    }
}

@MainActor
struct AllowAskMyNotesUseCase {
    private let repository: any AskRepository
    private let settings: SettingsStore

    init(repository: any AskRepository, settings: SettingsStore) {
        self.repository = repository
        self.settings = settings
    }

    /// The server first: only it can stop sending the notes to Google.
    func callAsFunction(_ isOn: Bool) async throws {
        guard settings.askMyNotes != isOn else { return }
        try await repository.allow(isOn)
        settings.askMyNotes = isOn
    }
}

@MainActor
struct ChooseEngineUseCase {
    private let allowAskMyNotes: AllowAskMyNotesUseCase
    private let settings: SettingsStore

    init(allowAskMyNotes: AllowAskMyNotesUseCase, settings: SettingsStore) {
        self.allowAskMyNotes = allowAskMyNotes
        self.settings = settings
    }

    /// "On this device" promises that nothing goes to Google, so Ask my notes goes off too. When
    /// that fails, the choice stays what it was.
    func callAsFunction(_ engine: AIEngine) async throws {
        if engine == .onDevice { try await allowAskMyNotes(false) }
        settings.aiEngine = engine
    }
}
