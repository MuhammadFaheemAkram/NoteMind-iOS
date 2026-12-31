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

    /// The id of this note in the account, exactly as the server has it: iOS writes a UUID in
    /// capitals and Android doesn't, and the server would take those for two notes.
    ///
    /// `nil` means that the note is not in the account yet. Optional, so that SwiftData opens an
    /// older store without a migration plan.
    var serverID: String?

    /// The original words of a spoken note. Optional for the same reason.
    var transcript: String?

    /// Many-to-many with `TagEntity`. The inverse is declared here only — SwiftData
    /// derives the other side. Deleting a note nullifies the link and leaves the tag
    /// in the library, which is the behaviour you want for shared labels.
    @Relationship(inverse: \TagEntity.notes)
    var tags: [TagEntity]

    /// AI output belongs to its note and has no meaning without it, so both relationships
    /// cascade: deleting a note removes its summary and its generated tasks.
    @Relationship(deleteRule: .cascade, inverse: \NoteSummaryEntity.note)
    var summary: NoteSummaryEntity?

    @Relationship(deleteRule: .cascade, inverse: \GeneratedTaskEntity.note)
    var generatedTasks: [GeneratedTaskEntity]

    @Relationship(deleteRule: .cascade, inverse: \ChatTurnEntity.note)
    var chatTurns: [ChatTurnEntity]

    init(
        id: UUID = UUID(),
        title: String,
        noteBody: String,
        createdAt: Date,
        updatedAt: Date,
        serverID: String? = nil,
        transcript: String? = nil,
        tags: [TagEntity] = [],
        summary: NoteSummaryEntity? = nil,
        generatedTasks: [GeneratedTaskEntity] = [],
        chatTurns: [ChatTurnEntity] = []
    ) {
        self.id = id
        self.title = title
        self.noteBody = noteBody
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.serverID = serverID
        self.transcript = transcript
        self.tags = tags
        self.summary = summary
        self.generatedTasks = generatedTasks
        self.chatTurns = chatTurns
    }
}
