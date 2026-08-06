//
//  SettingsStore.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The only place in the app that touches `UserDefaults`. Views read and write
/// preferences through this observable store (conventions §1), which also lets
/// tests inject a throwaway defaults suite.
@MainActor
@Observable
final class SettingsStore {

    private enum Key {
        static let appearance = "settings.appearance"
        static let summaryLength = "settings.summaryLength"
        static let streamingSpeed = "settings.streamingSpeed"
    }

    private let defaults: UserDefaults

    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }

    /// Read by `SummarizeNoteUseCase` on every run. The picker for it lands in Phase 5;
    /// the value exists now because the AI engine needs a point budget.
    var summaryLength: SummaryLength {
        didSet { defaults.set(summaryLength.rawValue, forKey: Key.summaryLength) }
    }

    /// Read by `AskNoteUseCase` on every question. Picker lands in Phase 5.
    var streamingSpeed: StreamingSpeed {
        didSet { defaults.set(streamingSpeed.rawValue, forKey: Key.streamingSpeed) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.appearance = defaults.string(forKey: Key.appearance)
            .flatMap(AppAppearance.init(rawValue:)) ?? .system
        self.summaryLength = defaults.string(forKey: Key.summaryLength)
            .flatMap(SummaryLength.init(rawValue:)) ?? .standard
        self.streamingSpeed = defaults.string(forKey: Key.streamingSpeed)
            .flatMap(StreamingSpeed.init(rawValue:)) ?? .natural
    }
}
