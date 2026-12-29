//
//  SettingsStore.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The only place that keeps preferences in `UserDefaults`. (Who is logged in is not a
/// preference; `LoginStore` keeps that.) Views read and write
/// preferences through this observable store (conventions §1), which also lets
/// tests inject a throwaway defaults suite.
@MainActor
@Observable
final class SettingsStore {

    private enum Key {
        static let appearance = "settings.appearance"
        static let summaryLength = "settings.summaryLength"
        static let streamingSpeed = "settings.streamingSpeed"
        static let aiEngine = "settings.aiEngine"
        static let askMyNotes = "settings.askMyNotes"
    }

    private let defaults: UserDefaults

    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }

    /// Read by `SummarizeNoteUseCase` on every run and set from Settings.
    var summaryLength: SummaryLength {
        didSet { defaults.set(summaryLength.rawValue, forKey: Key.summaryLength) }
    }

    /// Read by `AskNoteUseCase` on every question and set from Settings.
    var streamingSpeed: StreamingSpeed {
        didSet { defaults.set(streamingSpeed.rawValue, forKey: Key.streamingSpeed) }
    }

    /// Who answers. The device unless the user says otherwise, because the real AI sends the
    /// text of a note away.
    var aiEngine: AIEngine {
        didSet { defaults.set(aiEngine.rawValue, forKey: Key.aiEngine) }
    }

    /// Whether Google may get *all* notes, to answer questions about them. The choice belongs to
    /// the account and the server checks it; this is a copy for the screens. Change it with
    /// `AllowAskMyNotesUseCase`.
    var askMyNotes: Bool {
        didSet { defaults.set(askMyNotes, forKey: Key.askMyNotes) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.appearance = defaults.string(forKey: Key.appearance)
            .flatMap(AppAppearance.init(rawValue:)) ?? .system
        self.summaryLength = defaults.string(forKey: Key.summaryLength)
            .flatMap(SummaryLength.init(rawValue:)) ?? .standard
        self.streamingSpeed = defaults.string(forKey: Key.streamingSpeed)
            .flatMap(StreamingSpeed.init(rawValue:)) ?? .natural
        self.aiEngine = defaults.string(forKey: Key.aiEngine)
            .flatMap(AIEngine.init(rawValue:)) ?? .onDevice
        self.askMyNotes = defaults.bool(forKey: Key.askMyNotes)
    }

    /// For another user, who has not agreed to anything yet.
    func forgetAIChoices() {
        aiEngine = .onDevice
        askMyNotes = false
    }
}
