//
//  AppEnvironment.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The composition root. Everything the app depends on is built here once and
/// handed down through SwiftUI's environment — there is no service locator and no
/// third-party DI container (conventions §1).
///
/// Later phases extend this with the SwiftData container, repositories, use cases
/// and the `AIService`; the shape of the injection point stays the same.
@MainActor
@Observable
final class AppEnvironment {

    let settingsStore: SettingsStore
    let clock: any AppClock

    init(settingsStore: SettingsStore, clock: any AppClock = SystemClock()) {
        self.settingsStore = settingsStore
        self.clock = clock
    }

    /// Wiring used by the running app.
    static func live() -> AppEnvironment {
        AppEnvironment(settingsStore: SettingsStore())
    }

    /// Wiring used by SwiftUI previews — an isolated defaults suite so previews
    /// never mutate the real user's settings.
    static func preview() -> AppEnvironment {
        let defaults = UserDefaults(suiteName: "com.bitfuse.notemind.previews") ?? .standard
        return AppEnvironment(settingsStore: SettingsStore(defaults: defaults))
    }
}
