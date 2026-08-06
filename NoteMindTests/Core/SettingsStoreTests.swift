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

    // MARK: - Assistant preferences

    @Test("Assistant preferences start on their defaults")
    func assistantDefaults() {
        let store = SettingsStore(defaults: makeDefaults())

        #expect(store.summaryLength == .standard)
        #expect(store.streamingSpeed == .natural)
    }

    @Test("Summary length and typing speed both survive a new store")
    func assistantPreferencesPersist() {
        let defaults = makeDefaults()

        let store = SettingsStore(defaults: defaults)
        store.summaryLength = .detailed
        store.streamingSpeed = .instant

        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.summaryLength == .detailed)
        #expect(reloaded.streamingSpeed == .instant)
    }

    @Test("Unrecognised assistant values fall back rather than crashing")
    func unknownAssistantValuesFallBack() {
        let defaults = makeDefaults()
        defaults.set("epic", forKey: "settings.summaryLength")
        defaults.set("warp", forKey: "settings.streamingSpeed")

        let store = SettingsStore(defaults: defaults)

        #expect(store.summaryLength == .standard)
        #expect(store.streamingSpeed == .natural)
    }

    @Test("Each summary length maps to a distinct, increasing point budget")
    func summaryLengthBudgets() {
        let budgets = SummaryLength.allCases.map(\.maxPoints)

        #expect(budgets == budgets.sorted())
        #expect(Set(budgets).count == budgets.count)
        #expect(budgets.allSatisfy { $0 > 0 })
    }

    @Test("Typing speeds get slower in order, with instant at zero")
    func streamingSpeedDelays() {
        #expect(StreamingSpeed.instant.chunkDelay == .zero)
        #expect(StreamingSpeed.fast.chunkDelay < StreamingSpeed.natural.chunkDelay)
        #expect(StreamingSpeed.natural.chunkDelay < StreamingSpeed.slow.chunkDelay)
    }
}
