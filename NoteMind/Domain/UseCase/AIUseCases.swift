//
//  AIUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

@MainActor
struct SummarizeNoteUseCase {
    private let repository: any AIRepository
    private let settings: SettingsStore

    init(repository: any AIRepository, settings: SettingsStore) {
        self.repository = repository
        self.settings = settings
    }

    /// Reads the user's preferences here, so neither the view model nor the engine has to know
    /// the settings exist.
    /// - Parameter engine: overrides the setting for this one run.
    @discardableResult
    func callAsFunction(note: Note, engine: AIEngine? = nil) async throws -> NoteSummary {
        guard !note.body.isBlank else {
            throw AppError.ai("There's nothing to summarize yet — write some notes first.")
        }
        return try await repository.summarize(
            note: note,
            maxPoints: settings.summaryLength.maxPoints,
            engine: engine ?? settings.aiEngine
        )
    }
}

@MainActor
struct ExtractTasksUseCase {
    private let repository: any AIRepository
    private let settings: SettingsStore

    init(repository: any AIRepository, settings: SettingsStore) {
        self.repository = repository
        self.settings = settings
    }

    /// An empty result is a valid answer — the note simply has no action items — so only a
    /// blank note is treated as an error.
    @discardableResult
    func callAsFunction(note: Note, engine: AIEngine? = nil) async throws -> TaskExtraction {
        guard !note.body.isBlank else {
            throw AppError.ai("There's nothing to read yet — write some notes first.")
        }
        return try await repository.extractTasks(from: note, engine: engine ?? settings.aiEngine)
    }
}

@MainActor
struct ObserveSummaryUseCase {
    private let repository: any AIRepository

    init(repository: any AIRepository) {
        self.repository = repository
    }

    func callAsFunction(noteID: UUID) -> AsyncStream<NoteSummary?> {
        repository.observeSummary(noteID: noteID)
    }
}
