//
//  DemoLibrary.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// A small, coherent library used to regenerate the screenshots in `docs/screenshots/`.
///
/// Screenshots that are hand-built by tapping around are impossible to reproduce and go
/// stale silently. This makes them a build artifact: launch the app with
/// `-seedDemoLibrary`, and it comes up on a throwaway in-memory store containing exactly
/// the notes, tags, summary, tasks and conversation the documentation shows.
/// `docs/SCREENSHOTS.md` has the commands.
///
/// Every member's body is `#if DEBUG`, so nothing here ships in a release build.
@MainActor
enum DemoLibrary {

    static let launchArgument = "-seedDemoLibrary"

    static var isRequested: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(launchArgument)
        #else
        return false
        #endif
    }

    #if DEBUG

    /// Timestamps are scripted rather than "now" so the notes list shows a believable
    /// spread of ages instead of four notes all saying "now".
    private static let clock = ScriptedClock(now: Date())

    private static var didSeed = false

    /// An environment on the scripted clock over an in-memory store.
    ///
    /// `isUsingEphemeralStore` stays `false`: that flag means "the real database could not
    /// be opened", and Settings warns about it. Here the throwaway store is deliberate, so
    /// the warning would be a lie.
    static func makeEnvironment() -> AppEnvironment {
        let container = try! PersistenceController.makeContainer(inMemory: true)
        let defaults = UserDefaults(suiteName: "com.bitfuse.notemind.demo") ?? .standard
        defaults.removePersistentDomain(forName: "com.bitfuse.notemind.demo")

        return AppEnvironment(
            settingsStore: SettingsStore(defaults: defaults),
            modelContainer: container,
            clock: clock
        )
    }

    static func seedIfRequested(_ environment: AppEnvironment) async {
        guard isRequested, !didSeed else { return }
        didSeed = true

        do {
            try await seed(into: environment)
        } catch {
            assertionFailure("Demo seeding failed: \(error)")
        }
    }

    private static func seed(into environment: AppEnvironment) async throws {
        let reference = Date()

        let ideas = try environment.addTag(name: "Ideas", existingTagCount: 0)
        let personal = try environment.addTag(name: "Personal", existingTagCount: 1)
        let work = try environment.addTag(name: "Work", existingTagCount: 2)

        clock.set(reference.addingTimeInterval(-26 * 3600))
        try environment.deviceNotes.createNote(
            title: "Reading list",
            body: """
            Structured concurrency talk from WWDC. The SwiftData deep dive session. \
            A paper on extractive summarization worth revisiting before the next release.
            """,
            tagIDs: [ideas.id]
        )

        clock.set(reference.addingTimeInterval(-19 * 3600))
        let groceries = try environment.deviceNotes.createNote(
            title: "Groceries",
            body: """
            - [ ] Oat milk
            - [ ] Coffee beans
            - [x] Bread
            Pick up the parcel from the locker.
            """,
            tagIDs: [personal.id]
        )

        clock.set(reference.addingTimeInterval(-4 * 3600))
        let checklist = try environment.deviceNotes.createNote(
            title: "Release checklist",
            body: """
            TODO: write the migration note for the schema change.
            Update the changelog before the release.
            - [ ] Ask design about the empty state copy
            The team met on Friday to agree the date.
            """,
            tagIDs: [work.id]
        )

        clock.set(reference.addingTimeInterval(-38 * 60))
        let planning = try environment.deviceNotes.createNote(
            title: "Sprint planning",
            body: """
            We agreed to ship the editor this week, because the editor is what users asked for most.
            Marketing will publish a blog post about the release on Friday.
            Priya owns the migration note for the schema change.
            The summarizer runs entirely on device, so nothing is uploaded.
            """,
            tagIDs: [work.id, ideas.id]
        )

        // Assistant output, timestamped a few minutes ago.
        clock.set(reference.addingTimeInterval(-9 * 60))
        try await environment.summarizeNote(note: planning)
        try await environment.extractTasks(note: checklist)
        try await environment.extractTasks(note: groceries)

        clock.set(reference.addingTimeInterval(-6 * 60))
        try await ask("Who owns the migration note?", about: planning, in: environment)
        try await ask("What is marketing doing?", about: planning, in: environment)
    }

    private static func ask(
        _ question: String,
        about note: Note,
        in environment: AppEnvironment
    ) async throws {
        for try await _ in environment.askNote(note: note, question: question) {
            // Drained for its side effect: the repository persists both turns.
        }
    }

    /// A clock the caller positions explicitly, so seeded content has chosen timestamps.
    private final class ScriptedClock: AppClock, @unchecked Sendable {
        private let lock = NSLock()
        private var current: Date

        init(now: Date) {
            self.current = now
        }

        var now: Date {
            lock.withLock { current }
        }

        func set(_ date: Date) {
            lock.withLock { current = date }
        }
    }

    #else

    static func makeEnvironment() -> AppEnvironment { .live() }

    static func seedIfRequested(_ environment: AppEnvironment) async {}

    #endif
}
