//
//  AppEnvironment.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// The composition root. Everything the app depends on is built here once and
/// handed down through SwiftUI's environment — there is no service locator and no
/// third-party DI container (conventions §1).
///
/// Later phases extend this with the `AIService` and its use cases; the shape of the
/// injection point stays the same.
@MainActor
@Observable
final class AppEnvironment {

    let settingsStore: SettingsStore
    let clock: any AppClock
    let modelContainer: ModelContainer
    let noteRepository: any NoteRepository

    /// `true` when the on-disk store could not be opened and the app fell back to a
    /// throwaway in-memory one. Surfaced in Settings so the user is told their notes
    /// are not being saved, rather than discovering it after a relaunch.
    let isUsingEphemeralStore: Bool

    // MARK: Use cases

    let observeNotes: ObserveNotesUseCase
    let getNote: GetNoteUseCase
    let createNote: CreateNoteUseCase
    let updateNote: UpdateNoteUseCase
    let deleteNote: DeleteNoteUseCase
    let searchNotes: SearchNotesUseCase
    let observeTags: ObserveTagsUseCase
    let addTag: AddTagUseCase

    init(
        settingsStore: SettingsStore,
        modelContainer: ModelContainer,
        clock: any AppClock = SystemClock(),
        isUsingEphemeralStore: Bool = false
    ) {
        self.settingsStore = settingsStore
        self.modelContainer = modelContainer
        self.clock = clock
        self.isUsingEphemeralStore = isUsingEphemeralStore

        let repository = SwiftDataNoteRepository(container: modelContainer, clock: clock)
        self.noteRepository = repository

        self.observeNotes = ObserveNotesUseCase(repository: repository)
        self.getNote = GetNoteUseCase(repository: repository)
        self.createNote = CreateNoteUseCase(repository: repository)
        self.updateNote = UpdateNoteUseCase(repository: repository)
        self.deleteNote = DeleteNoteUseCase(repository: repository)
        self.searchNotes = SearchNotesUseCase()
        self.observeTags = ObserveTagsUseCase(repository: repository)
        self.addTag = AddTagUseCase(repository: repository)
    }

    /// Wiring used by the running app.
    static func live() -> AppEnvironment {
        do {
            return AppEnvironment(
                settingsStore: SettingsStore(),
                modelContainer: try PersistenceController.makeContainer()
            )
        } catch {
            // A corrupt or unreadable store shouldn't be a launch crash. Run on an
            // in-memory container and tell the user in Settings.
            return AppEnvironment(
                settingsStore: SettingsStore(),
                modelContainer: try! PersistenceController.makeContainer(inMemory: true),
                isUsingEphemeralStore: true
            )
        }
    }

    /// Wiring used by SwiftUI previews — an in-memory store and an isolated defaults
    /// suite, so previews never touch the real user's notes or settings.
    static func preview(seeded: Bool = true) -> AppEnvironment {
        let defaults = UserDefaults(suiteName: "com.bitfuse.notemind.previews") ?? .standard
        let container = try! PersistenceController.makeContainer(inMemory: true)
        let environment = AppEnvironment(
            settingsStore: SettingsStore(defaults: defaults),
            modelContainer: container,
            isUsingEphemeralStore: true
        )
        if seeded {
            try? environment.seedPreviewContent()
        }
        return environment
    }

    private func seedPreviewContent() throws {
        let work = try addTag(name: "Work", existingTagCount: 0)
        let ideas = try addTag(name: "Ideas", existingTagCount: 1)

        try createNote(
            title: "Sprint planning",
            body: """
            We agreed to ship the editor this week.
            TODO: write the migration note for the schema change.
            Need to ask design about the empty state copy.
            """,
            tagIDs: [work.id]
        )
        try createNote(
            title: "Reading list",
            body: "Structured concurrency talk from WWDC. The SwiftData deep dive. Notes on extractive summarization.",
            tagIDs: [ideas.id]
        )
    }
}
