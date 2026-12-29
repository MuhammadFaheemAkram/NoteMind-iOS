//
//  NoteSummary.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The key points the assistant pulled out of a note. A note has at most one summary;
/// re-running Summarize replaces it.
struct NoteSummary: Sendable, Equatable {
    let noteID: UUID
    let points: [String]
    let generatedAt: Date
    let source: AnswerSource

    init(noteID: UUID, points: [String], generatedAt: Date, source: AnswerSource = .onDevice) {
        self.noteID = noteID
        self.points = points
        self.generatedAt = generatedAt
        self.source = source
    }
}
