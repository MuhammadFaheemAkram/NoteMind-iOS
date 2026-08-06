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
    }

    private let defaults: UserDefaults

    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Key.appearance)
        self.appearance = stored.flatMap(AppAppearance.init(rawValue:)) ?? .system
    }
}
