//
//  TagUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

@MainActor
struct ObserveTagsUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction() -> AsyncStream<[Tag]> {
        repository.observeTags()
    }
}

@MainActor
struct AddTagUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    /// Picks the next swatch in the palette so a library of tags stays visually varied
    /// without asking the user to choose a colour.
    @discardableResult
    func callAsFunction(name: String, existingTagCount: Int) throws -> Tag {
        let swatches = Theme.Palette.tagSwatches
        let colorHex = swatches[existingTagCount % swatches.count]
        return try repository.addTag(name: name, colorHex: colorHex)
    }
}

@MainActor
struct UpdateTagUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID, name: String, colorHex: String) throws {
        try repository.updateTag(id: id, name: name, colorHex: colorHex)
    }
}

@MainActor
struct DeleteTagUseCase {
    private let repository: any NoteRepository

    init(repository: any NoteRepository) {
        self.repository = repository
    }

    func callAsFunction(id: UUID) throws {
        try repository.deleteTag(id: id)
    }
}
