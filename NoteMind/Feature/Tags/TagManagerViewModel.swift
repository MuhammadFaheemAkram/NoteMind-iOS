//
//  TagManagerViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// A tag plus how many notes carry it — the count comes from the note stream rather than
/// the store, so no extra query is needed.
struct TagUsage: Identifiable, Equatable {
    let tag: Tag
    let noteCount: Int

    var id: UUID { tag.id }

    var usageDescription: String {
        switch noteCount {
        case 0: "Not used yet"
        case 1: "1 note"
        default: "\(noteCount) notes"
        }
    }
}

@MainActor
@Observable
final class TagManagerViewModel {

    private(set) var tags: [TagUsage] = []
    private(set) var errorMessage: String?

    private let observeTags: ObserveTagsUseCase
    private let observeNotes: ObserveNotesUseCase
    private let updateTag: UpdateTagUseCase
    private let deleteTag: DeleteTagUseCase

    private var allTags: [Tag] = []
    private var notes: [Note] = []

    // Counts come from the note stream, which arrives independently of the tag stream.
    // Publishing before both have landed would show every tag as unused for a frame.
    private var hasTags = false
    private var hasNotes = false

    var isEmpty: Bool { tags.isEmpty }

    init(
        observeTags: ObserveTagsUseCase,
        observeNotes: ObserveNotesUseCase,
        updateTag: UpdateTagUseCase,
        deleteTag: DeleteTagUseCase
    ) {
        self.observeTags = observeTags
        self.observeNotes = observeNotes
        self.updateTag = updateTag
        self.deleteTag = deleteTag
    }

    convenience init(environment: AppEnvironment) {
        self.init(
            observeTags: environment.observeTags,
            observeNotes: environment.observeNotes,
            updateTag: environment.updateTag,
            deleteTag: environment.deleteTag
        )
    }

    func start() async {
        let notesTask = Task { [weak self] in
            guard let self else { return }
            for await notes in self.observeNotes() {
                self.notes = notes
                self.hasNotes = true
                self.rebuild()
            }
        }
        defer { notesTask.cancel() }

        for await tags in observeTags() {
            allTags = tags
            hasTags = true
            rebuild()
        }
    }

    func rename(_ tag: Tag, to name: String, colorHex: String) {
        do {
            try updateTag(id: tag.id, name: name, colorHex: colorHex)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func delete(_ tag: Tag) {
        do {
            try deleteTag(id: tag.id)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func rebuild() {
        guard hasTags, hasNotes else { return }

        tags = allTags.map { tag in
            TagUsage(tag: tag, noteCount: notes.filter { $0.tags.contains(tag) }.count)
        }
    }

    private static func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
