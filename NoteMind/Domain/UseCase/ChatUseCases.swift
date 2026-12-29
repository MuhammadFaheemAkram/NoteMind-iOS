//
//  ChatUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

@MainActor
struct AskNoteUseCase {
    private let repository: any AIRepository
    private let settings: SettingsStore

    init(repository: any AIRepository, settings: SettingsStore) {
        self.repository = repository
        self.settings = settings
    }

    /// Returns the stream rather than the answer: the caller renders chunks as they land
    /// and cancels by cancelling its own task. Reads the preferences here so neither the view
    /// model nor the engine has to know the settings exist.
    /// - Parameter engine: overrides the setting for this one question.
    func callAsFunction(note: Note, question: String, engine: AIEngine? = nil) -> AIStream {
        repository.ask(
            note: note,
            question: question,
            options: AIRunOptions(
                chunkDelay: settings.streamingSpeed.chunkDelay,
                engine: engine ?? settings.aiEngine
            )
        )
    }

    /// Who will be asked, so the screen can say where the text goes before it goes there.
    var chosenEngine: AIEngine { settings.aiEngine }
}

@MainActor
struct LoadChatHistoryUseCase {
    private let repository: any AIRepository

    init(repository: any AIRepository) {
        self.repository = repository
    }

    func callAsFunction(noteID: UUID) throws -> [ChatMessage] {
        try repository.chatHistory(noteID: noteID)
    }
}

@MainActor
struct ClearChatUseCase {
    private let repository: any AIRepository

    init(repository: any AIRepository) {
        self.repository = repository
    }

    func callAsFunction(noteID: UUID) throws {
        try repository.clearChat(noteID: noteID)
    }
}
