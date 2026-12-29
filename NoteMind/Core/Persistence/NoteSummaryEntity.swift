//
//  NoteSummaryEntity.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// The persisted result of a Summarize run. One per note — re-running replaces the points
/// rather than accumulating history.
@Model
final class NoteSummaryEntity {

    var points: [String]
    var generatedAt: Date

    /// Who wrote it. `nil` for summaries from before there was a choice.
    var engineRaw: String?

    /// Owning note. The cascade rule lives on `NoteEntity.summary`, so deleting a note
    /// takes its summary with it.
    var note: NoteEntity?

    init(points: [String], generatedAt: Date, engineRaw: String? = nil, note: NoteEntity? = nil) {
        self.points = points
        self.generatedAt = generatedAt
        self.engineRaw = engineRaw
        self.note = note
    }
}
