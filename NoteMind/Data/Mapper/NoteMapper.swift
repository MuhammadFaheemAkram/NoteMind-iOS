//
//  NoteMapper.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The boundary between persistence and domain. Mapping is explicit rather than
/// automatic so a schema change can't quietly reshape the domain model — and so the
/// non-`Sendable` `@Model` objects never leave the data layer.
enum NoteMapper {

    static func toDomain(_ entity: NoteEntity) -> Note {
        Note(
            id: entity.id,
            title: entity.title,
            body: entity.noteBody,
            // Sorted so a note's chips render in a stable order between launches;
            // SwiftData does not guarantee relationship ordering.
            tags: entity.tags.map(TagMapper.toDomain).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
            createdAt: entity.createdAt,
            updatedAt: entity.updatedAt,
            transcript: entity.transcript
        )
    }
}

enum TagMapper {

    static func toDomain(_ entity: TagEntity) -> Tag {
        Tag(id: entity.id, name: entity.name, colorHex: entity.colorHex)
    }
}
