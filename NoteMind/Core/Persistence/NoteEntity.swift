//
//  NoteEntity.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// SwiftData's persistence model for a note. Deliberately separate from the domain
/// `Note` struct: `@Model` classes are reference types, are not `Sendable`, and are
/// bound to the context that created them, so they must not escape the data layer.
///
/// `id` carries no `@Attribute(.unique)`: unique constraints trap inside SwiftData on
/// in-memory stores, which is what the tests use. Uniqueness is guaranteed anyway —
/// ids are freshly generated `UUID`s and only the repository creates entities.
@Model
final class NoteEntity {

    var id: UUID
    var title: String
    var noteBody: String
    var createdAt: Date
    var updatedAt: Date

    /// Many-to-many with `TagEntity`. The inverse is declared here only — SwiftData
    /// derives the other side. Deleting a note nullifies the link and leaves the tag
    /// in the library, which is the behaviour you want for shared labels.
    @Relationship(inverse: \TagEntity.notes)
    var tags: [TagEntity]

    init(
        id: UUID = UUID(),
        title: String,
        noteBody: String,
        createdAt: Date,
        updatedAt: Date,
        tags: [TagEntity] = []
    ) {
        self.id = id
        self.title = title
        self.noteBody = noteBody
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.tags = tags
    }
}
