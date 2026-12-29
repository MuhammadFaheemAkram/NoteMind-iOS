//
//  ChatMessage.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// One turn in a note's Ask conversation. Chat history is scoped to a single note —
/// there is no library-wide conversation, because the assistant only ever answers from
/// the note in front of you.
struct ChatMessage: Identifiable, Sendable, Equatable {

    enum Role: String, Sendable, Equatable {
        case user
        case assistant
    }

    let id: UUID
    let noteID: UUID
    let role: Role
    var text: String
    let createdAt: Date
    /// Who answered. Means nothing for a question.
    let source: AnswerSource

    init(
        id: UUID = UUID(),
        noteID: UUID,
        role: Role,
        text: String,
        createdAt: Date,
        source: AnswerSource = .onDevice
    ) {
        self.id = id
        self.noteID = noteID
        self.role = role
        self.text = text
        self.createdAt = createdAt
        self.source = source
    }
}
