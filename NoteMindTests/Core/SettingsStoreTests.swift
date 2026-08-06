//
//  SettingsStoreTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
struct SettingsStoreTests {

    /// Each test gets a throwaway defaults suite so they never touch the simulator's
    /// real preferences or each other's.
    private func makeDefaults(function: String = #function) -> UserDefaults {
        let name = "notemind.tests.\(function).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("Appearance defaults to following the system")
    func defaultsToSystem() {
        let store = SettingsStore(defaults: makeDefaults())
        #expect(store.appearance == .system)
    }

    @Test("Changing the appearance survives a new store over the same defaults")
    func appearancePersists() {
        let defaults = makeDefaults()

        let store = SettingsStore(defaults: defaults)
        store.appearance = .dark

        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.appearance == .dark)
    }

    @Test("An unrecognised stored value falls back to system instead of crashing")
    func unknownStoredValueFallsBack() {
        let defaults = makeDefaults()
        defaults.set("solar-flare", forKey: "settings.appearance")

        let store = SettingsStore(defaults: defaults)

        #expect(store.appearance == .system)
    }
}
