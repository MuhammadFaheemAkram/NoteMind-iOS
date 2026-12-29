//
//  GeneratedTaskEntity.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// A persisted action item extracted from a note.
///
/// `isDone` is the one field the user edits directly, which is why tasks survive a re-run
/// of Extract Tasks: the repository keeps any task whose text still matches.
@Model
final class GeneratedTaskEntity {

    var id: UUID
    var text: String
    var isDone: Bool
    var createdAt: Date

    /// Position within its note, refreshed on every extraction run. Tasks created in one
    /// run share a timestamp, so without this their order would be undefined.
    var orderIndex: Int

    // From the real AI only. Optional, so that SwiftData opens an older store without a
    // migration plan.

    /// The exact words of the note. Finds this task again on the next run.
    var quote: String?
    var dueText: String?
    /// A day such as "2027-03-05".
    var dueDay: String?

    /// Owning note. Deleting a note cascades to its tasks via `NoteEntity.generatedTasks`.
    var note: NoteEntity?

    init(
        id: UUID = UUID(),
        text: String,
        isDone: Bool = false,
        orderIndex: Int = 0,
        createdAt: Date,
        quote: String? = nil,
        dueText: String? = nil,
        dueDay: String? = nil,
        note: NoteEntity? = nil
    ) {
        self.id = id
        self.text = text
        self.isDone = isDone
        self.orderIndex = orderIndex
        self.createdAt = createdAt
        self.quote = quote
        self.dueText = dueText
        self.dueDay = dueDay
        self.note = note
    }
}
