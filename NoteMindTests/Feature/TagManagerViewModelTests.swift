//
//  TagManagerViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
@Suite(.serialized)
struct TagManagerViewModelTests {

    private func makeViewModel(_ repository: SwiftDataNoteRepository) -> TagManagerViewModel {
        TagManagerViewModel(
            observeTags: ObserveTagsUseCase(repository: repository),
            observeNotes: ObserveNotesUseCase(repository: repository),
            updateTag: UpdateTagUseCase(repository: repository),
            deleteTag: DeleteTagUseCase(repository: repository)
        )
    }

    private func withStarted(
        _ viewModel: TagManagerViewModel,
        expectingTags expected: Int,
        _ operation: (TagManagerViewModel) async throws -> Void
    ) async throws {
        let task = Task { await viewModel.start() }
        await waitUntil { viewModel.tags.count == expected }
        try await operation(viewModel)
        task.cancel()
    }

    @Test("A library with no tags is empty")
    func emptyLibrary() async throws {
        let repository = try TestFactory.makeRepository()

        try await withStarted(makeViewModel(repository), expectingTags: 0) { viewModel in
            #expect(viewModel.isEmpty)
        }
    }

    @Test("Each tag reports how many notes use it")
    func reportsUsageCounts() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let ideas = try repository.addTag(name: "Ideas", colorHex: "#2FB673")
        try repository.createNote(title: "One", body: "", tagIDs: [work.id])
        try repository.createNote(title: "Two", body: "", tagIDs: [work.id])

        try await withStarted(makeViewModel(repository), expectingTags: 2) { viewModel in
            let byName = Dictionary(uniqueKeysWithValues: viewModel.tags.map { ($0.tag.name, $0) })
            #expect(byName["Work"]?.noteCount == 2)
            #expect(byName["Work"]?.usageDescription == "2 notes")
            #expect(byName["Ideas"]?.noteCount == 0)
            #expect(byName["Ideas"]?.usageDescription == "Not used yet")
            #expect(ideas.name == "Ideas")
        }
    }

    @Test("A tag used by one note reads in the singular")
    func singularUsage() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        try repository.createNote(title: "One", body: "", tagIDs: [work.id])

        try await withStarted(makeViewModel(repository), expectingTags: 1) { viewModel in
            await waitUntil { viewModel.tags.first?.noteCount == 1 }
            #expect(viewModel.tags[0].usageDescription == "1 note")
        }
    }

    @Test("Renaming and recolouring updates the tag everywhere")
    func renameAndRecolour() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let note = try repository.createNote(title: "One", body: "", tagIDs: [work.id])

        try await withStarted(makeViewModel(repository), expectingTags: 1) { viewModel in
            viewModel.rename(work, to: "Job", colorHex: "#E4A11B")
            await waitUntil { viewModel.tags.first?.tag.name == "Job" }

            #expect(viewModel.tags[0].tag.colorHex == "#E4A11B")
            #expect(viewModel.errorMessage == nil)
        }

        // The note carries the renamed tag, not a copy.
        let updated = try repository.note(id: note.id)
        #expect(updated?.tags.map(\.name) == ["Job"])
        #expect(updated?.tags.first?.id == work.id)
    }

    @Test("Renaming onto an existing tag's name is rejected")
    func rejectsDuplicateName() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        try repository.addTag(name: "Ideas", colorHex: "#2FB673")

        try await withStarted(makeViewModel(repository), expectingTags: 2) { viewModel in
            viewModel.rename(work, to: "ideas", colorHex: work.colorHex)

            #expect(viewModel.errorMessage != nil)
            #expect(viewModel.tags.contains { $0.tag.name == "Work" })
        }
    }

    @Test("Recolouring without changing the name is allowed")
    func recolourKeepingName() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        try await withStarted(makeViewModel(repository), expectingTags: 1) { viewModel in
            viewModel.rename(work, to: "Work", colorHex: "#E4A11B")
            await waitUntil { viewModel.tags.first?.tag.colorHex == "#E4A11B" }

            #expect(viewModel.errorMessage == nil)
        }
    }

    @Test("A blank name is rejected")
    func rejectsBlankName() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")

        try await withStarted(makeViewModel(repository), expectingTags: 1) { viewModel in
            viewModel.rename(work, to: "   ", colorHex: work.colorHex)

            #expect(viewModel.errorMessage != nil)
            #expect(viewModel.tags[0].tag.name == "Work")
        }
    }

    @Test("Deleting a tag removes it from the library and from its notes, keeping the notes")
    func deleteDetachesFromNotes() async throws {
        let repository = try TestFactory.makeRepository()
        let work = try repository.addTag(name: "Work", colorHex: "#5B6CF0")
        let note = try repository.createNote(title: "One", body: "Body", tagIDs: [work.id])

        try await withStarted(makeViewModel(repository), expectingTags: 1) { viewModel in
            viewModel.delete(work)
            await waitUntil { viewModel.tags.isEmpty }

            #expect(viewModel.isEmpty)
        }

        let survivor = try repository.note(id: note.id)
        #expect(survivor?.title == "One")
        #expect(survivor?.tags.isEmpty == true)
    }
}
