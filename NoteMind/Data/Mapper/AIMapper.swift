//
//  AIMapper.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

enum SummaryMapper {

    /// Returns `nil` for an orphaned row — a summary with no owning note can't be addressed
    /// by the domain, which keys everything on `noteID`.
    static func toDomain(_ entity: NoteSummaryEntity) -> NoteSummary? {
        guard let noteID = entity.note?.id else { return nil }
        return NoteSummary(noteID: noteID, points: entity.points, generatedAt: entity.generatedAt)
    }
}

enum GeneratedTaskMapper {

    static func toDomain(_ entity: GeneratedTaskEntity) -> GeneratedTask? {
        guard let noteID = entity.note?.id else { return nil }
        return GeneratedTask(
            id: entity.id,
            noteID: noteID,
            text: entity.text,
            isDone: entity.isDone,
            createdAt: entity.createdAt
        )
    }
}
