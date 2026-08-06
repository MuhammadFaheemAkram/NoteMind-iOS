//
//  TagEntity.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// SwiftData's persistence model for a tag.
///
/// No `@Attribute(.unique)` anywhere here. Name uniqueness is enforced in
/// `SwiftDataNoteRepository` with an explicit case-insensitive lookup, which is easier
/// to reason about than a constraint's silent upsert — and SwiftData's unique
/// constraints trap on the in-memory stores the tests run against.
@Model
final class TagEntity {

    var id: UUID
    var name: String
    var colorHex: String
    var notes: [NoteEntity]

    init(
        id: UUID = UUID(),
        name: String,
        colorHex: String,
        notes: [NoteEntity] = []
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.notes = notes
    }
}
