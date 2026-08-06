//
//  GeneratedTask.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// An action item the assistant found in a note. "Generated" rather than "Task" because
/// the user never types these directly — they come out of a note's text.
struct GeneratedTask: Identifiable, Sendable, Equatable {
    let id: UUID
    let noteID: UUID
    var text: String
    var isDone: Bool
    let createdAt: Date

    init(
        id: UUID = UUID(),
        noteID: UUID,
        text: String,
        isDone: Bool = false,
        createdAt: Date
    ) {
        self.id = id
        self.noteID = noteID
        self.text = text
        self.isDone = isDone
        self.createdAt = createdAt
    }
}
