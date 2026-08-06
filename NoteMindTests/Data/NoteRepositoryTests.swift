//
//  NoteRepositoryTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// Exercises the real SwiftData implementation against an in-memory container, so
/// these cover the mapping and the store's behaviour — not a fake's approximation.
///
/// Serialized because the observation tests advance by yielding the main actor;
/// running them alongside other main-actor suites makes those yields unpredictable.
@MainActor
@Suite(.serialized)
struct NoteRepositoryTests {

    // MARK: - CRUD

    @Test("A created note round-trips out of the store")
    func createPersistsNote() throws {
        let clock = FixedClock()
        let repository = try TestFactory.makeRepository(clock: clock)

        let created = try repository.createNote(title: "Sprint planning", body: "Ship the editor.", tagIDs: [])

        let loaded = try repository.note(id: created.id)
        #expect(loaded?.title == "Sprint planning")
        #expect(loaded?.body == "Ship the editor.")
        #expect(loaded?.createdAt == clock.now)
        #expect(loaded?.updatedAt == clock.now)
    }

    @Test("Titles are trimmed on the way in")
    func createTrimsTitle() throws {
        let repository = try TestFactory.makeRepository()

        let created = try repository.createNote(title: "   Groceries \n", body: "", tagIDs: [])

        #expect(created.title == "Groceries")
    }

    @Test("Looking up an id that isn't there returns nil rather than throwing")
    func noteForUnknownIDIsNil() throws {
        let repository = try TestFactory.makeRepository()

        let missing = try repository.note(id: UUID())
        #expect(missing == nil)
    }

    @Test("Updating replaces the content and moves updatedAt forward")
    func updateChangesContentAndTimestamp() throws {
        let clock = FixedClock()
        let repository = try TestFactory.makeRepository(clock: clock)
        let created = try repository.createNote(title: "Draft", body: "First pass", tagIDs: [])

        clock.advance(by: 600)
        try repository.updateNote(id: created.id, title: "Final", body: "Second pass", tagIDs: [])

        let loaded = try repository.note(id: created.id)
        #expect(loaded?.title == "Final")
        #expect(loaded?.body == "Second pass")
        #expect(loaded?.createdAt == created.createdAt)
        #expect(loaded?.updatedAt == created.createdAt.addingTimeInterval(600))
    }

    @Test("Updating a note that doesn't exist throws notFound")
    func updateMissingNoteThrows() throws {
        let repository = try TestFactory.makeRepository()

        #expect(throws: AppError.notFound) {
            try repository.updateNote(id: UUID(), title: "x", body: "y", tagIDs: [])
        }
    }

    @Test("Deleting removes the note from the store")
    func deleteRemovesNote() throws {
        let repository = try TestFactory.makeRepository()
        let created = try repository.createNote(title: "Temporary", body: "", tagIDs: [])

        try repository.deleteNote(id: created.id)

        let remaining = try repository.note(id: created.id)
        #expect(remaining == nil)
    }

    @Test("Deleting a note that doesn't exist throws notFound")
    func deleteMissingNoteThrows() throws {
        let repository = try TestFactory.makeRepository()

        #expect(throws: AppError.notFound) {
            try repository.deleteNote(id: UUID())
        }
    }

    // MARK: - Ordering

    @Test("Notes come back newest-updated first")
    func notesAreSortedByUpdatedDescending() async throws {
        let clock = FixedClock()
        let repository = try TestFactory.makeRepository(clock: clock)

        let first = try repository.createNote(title: "First", body: "", tagIDs: [])
        clock.advance(by: 60)
        let second = try repository.createNote(title: "Second", body: "", tagIDs: [])
        clock.advance(by: 60)
        try repository.updateNote(id: first.id, title: "First edited", body: "", tagIDs: [])

        let probe = StreamProbe(repository.observeNotes())
        defer { probe.stop() }

        let notes = await probe.waitFor(count: 1)
        #expect(notes?.map(\.id) == [first.id, second.id])
    }

    // MARK: - Tags

    @Test("A tag can be created and attached to a note")
    func tagsAttachToNotes() throws {
        let repository = try TestFactory.makeRepository()
        let tag = try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        let note = try repository.createNote(title: "Standup", body: "", tagIDs: [tag.id])

        let loaded = try repository.note(id: note.id)
        #expect(loaded?.tags == [tag])
    }

    @Test("Adding a tag whose name already exists reuses it instead of duplicating")
    func addingDuplicateTagReturnsExisting() throws {
        let repository = try TestFactory.makeRepository()
        let original = try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        // Different capitalisation and padding — still the same tag.
        let again = try repository.addTag(name: "  work ", colorHex: "#2FB673")

        #expect(again.id == original.id)
        #expect(again.colorHex == "#5B6CF0")
    }

    @Test("A tag needs a name")
    func blankTagNameThrows() throws {
        let repository = try TestFactory.makeRepository()

        #expect(throws: AppError.self) {
            try repository.addTag(name: "   ", colorHex: "#5B6CF0")
        }
    }

    @Test("Updating a note replaces its whole tag set")
    func updateReplacesTags() throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let ideas = try repository.addTag(name: "Ideas", colorHex: "#2FB673")
        let note = try repository.createNote(title: "Note", body: "", tagIDs: [work.id])

        try repository.updateNote(id: note.id, title: "Note", body: "", tagIDs: [ideas.id])

        let loaded = try repository.note(id: note.id)
        #expect(loaded?.tags == [ideas])
    }

    @Test("Deleting a note leaves its tags in the library for other notes")
    func deletingNoteKeepsTags() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let note = try repository.createNote(title: "Note", body: "", tagIDs: [work.id])

        try repository.deleteNote(id: note.id)

        let probe = StreamProbe(repository.observeTags())
        defer { probe.stop() }

        let tags = await probe.waitFor(count: 1)
        #expect(tags == [work])
    }

    @Test("Tags are observed in alphabetical order")
    func tagsAreSortedByName() async throws {
        let repository = try TestFactory.makeRepository()
        try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        try repository.addTag(name: "Admin", colorHex: "#2FB673")
        try repository.addTag(name: "ideas", colorHex: "#E4A11B")

        let probe = StreamProbe(repository.observeTags())
        defer { probe.stop() }

        let tags = await probe.waitFor(count: 1)
        #expect(tags?.map(\.name) == ["Admin", "ideas", "Work"])
    }

    @Test("A tag can be renamed and recoloured")
    func updateTag() throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let note = try repository.createNote(title: "Note", body: "", tagIDs: [work.id])

        try repository.updateTag(id: work.id, name: "Job", colorHex: "#E4A11B")

        let loaded = try repository.note(id: note.id)
        #expect(loaded?.tags == [Tag(id: work.id, name: "Job", colorHex: "#E4A11B")])
    }

    @Test("Renaming a tag onto another tag's name throws")
    func updateTagToDuplicateNameThrows() throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        try repository.addTag(name: "Ideas", colorHex: "#2FB673")

        #expect(throws: AppError.self) {
            try repository.updateTag(id: work.id, name: "ideas", colorHex: "#5B6CF0")
        }
    }

    @Test("Recolouring a tag while keeping its own name is allowed")
    func updateTagKeepingOwnName() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        try repository.updateTag(id: work.id, name: "Work", colorHex: "#E4A11B")

        let probe = StreamProbe(repository.observeTags())
        defer { probe.stop() }
        let tags = await probe.waitFor(count: 1)
        #expect(tags?.first?.colorHex == "#E4A11B")
    }

    @Test("Updating a blank name or an unknown tag throws")
    func updateTagValidation() throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        #expect(throws: AppError.self) {
            try repository.updateTag(id: work.id, name: "  ", colorHex: "#5B6CF0")
        }
        #expect(throws: AppError.notFound) {
            try repository.updateTag(id: UUID(), name: "Anything", colorHex: "#5B6CF0")
        }
    }

    @Test("Deleting a tag detaches it from notes without deleting them")
    func deleteTagKeepsNotes() throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let ideas = try repository.addTag(name: "Ideas", colorHex: "#2FB673")
        let note = try repository.createNote(title: "Note", body: "Body", tagIDs: [work.id, ideas.id])

        try repository.deleteTag(id: work.id)

        let loaded = try repository.note(id: note.id)
        #expect(loaded?.title == "Note")
        #expect(loaded?.tags == [ideas])
    }

    @Test("Deleting an unknown tag throws notFound")
    func deleteUnknownTagThrows() throws {
        let repository = try TestFactory.makeRepository()

        #expect(throws: AppError.notFound) { try repository.deleteTag(id: UUID()) }
    }

    // MARK: - Observation

    @Test("The notes stream emits the current contents immediately")
    func observeEmitsInitialValue() async throws {
        let repository = try TestFactory.makeRepository()
        try repository.createNote(title: "Existing", body: "", tagIDs: [])

        let probe = StreamProbe(repository.observeNotes())
        defer { probe.stop() }

        let notes = await probe.waitFor(count: 1)
        #expect(notes?.map(\.title) == ["Existing"])
    }

    @Test("The notes stream re-emits after a create, an update and a delete")
    func observeEmitsAfterEveryMutation() async throws {
        let repository = try TestFactory.makeRepository()
        let probe = StreamProbe(repository.observeNotes())
        defer { probe.stop() }

        let initial = await probe.waitFor(count: 1)
        #expect(initial?.isEmpty == true)

        let created = try repository.createNote(title: "One", body: "", tagIDs: [])
        let afterCreate = await probe.waitFor(count: 2)
        #expect(afterCreate?.map(\.title) == ["One"])

        try repository.updateNote(id: created.id, title: "One edited", body: "", tagIDs: [])
        let afterUpdate = await probe.waitFor(count: 3)
        #expect(afterUpdate?.map(\.title) == ["One edited"])

        try repository.deleteNote(id: created.id)
        let afterDelete = await probe.waitFor(count: 4)
        #expect(afterDelete?.isEmpty == true)
    }

    @Test("Two observers both receive the same update")
    func multipleObserversAreBroadcastTo() async throws {
        let repository = try TestFactory.makeRepository()
        let first = StreamProbe(repository.observeNotes())
        let second = StreamProbe(repository.observeNotes())
        defer {
            first.stop()
            second.stop()
        }

        _ = await first.waitFor(count: 1)
        _ = await second.waitFor(count: 1)

        try repository.createNote(title: "Shared", body: "", tagIDs: [])

        let firstUpdate = await first.waitFor(count: 2)
        let secondUpdate = await second.waitFor(count: 2)
        #expect(firstUpdate?.map(\.title) == ["Shared"])
        #expect(secondUpdate?.map(\.title) == ["Shared"])
    }

    @Test("A cancelled consumer stops receiving, and writes still succeed without it")
    func cancellingConsumerDetachesIt() async throws {
        let repository = try TestFactory.makeRepository()
        let cancelled = StreamProbe(repository.observeNotes())
        _ = await cancelled.waitFor(count: 1)

        cancelled.stop()
        await settle()

        let created = try repository.createNote(title: "After cancellation", body: "", tagIDs: [])

        #expect(cancelled.values.count == 1)
        let stored = try repository.note(id: created.id)
        #expect(stored?.title == "After cancellation")
    }
}
