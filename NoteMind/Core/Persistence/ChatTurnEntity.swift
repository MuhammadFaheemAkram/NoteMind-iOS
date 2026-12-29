//
//  ChatTurnEntity.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// One persisted turn of a note's Ask conversation.
///
/// The role is stored as its raw string rather than the enum: SwiftData can persist enums,
/// but a plain `String` keeps the store readable and means an unrecognised value from a
/// future version is skipped by the mapper instead of failing to decode.
@Model
final class ChatTurnEntity {

    var id: UUID
    var roleRaw: String
    var text: String
    var createdAt: Date

    /// Position within the conversation. Turns can share a timestamp, so ordering needs
    /// something the clock can't tie.
    var orderIndex: Int

    /// Who answered. `nil` for a question, and for answers from before there was a choice.
    /// Optional, so that SwiftData opens an older store without a migration plan.
    var engineRaw: String?

    /// Owning note. Deleting a note cascades to its conversation.
    var note: NoteEntity?

    init(
        id: UUID = UUID(),
        roleRaw: String,
        text: String,
        orderIndex: Int,
        createdAt: Date,
        engineRaw: String? = nil,
        note: NoteEntity? = nil
    ) {
        self.id = id
        self.roleRaw = roleRaw
        self.text = text
        self.orderIndex = orderIndex
        self.createdAt = createdAt
        self.engineRaw = engineRaw
        self.note = note
    }
}
