//
//  Note.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The domain representation of a note. Everything above the data layer — view models,
/// use cases and the AI engine — works with this type, never with the `@Model` class, so
/// persistence stays swappable and values stay `Sendable`.
struct Note: Identifiable, Sendable, Equatable {
    let id: UUID
    var title: String
    var body: String
    var tags: [Tag]
    let createdAt: Date
    var updatedAt: Date
    /// What was said, word for word, when the note was spoken. Only to look at: no AI reads it.
    let transcript: String?

    init(
        id: UUID = UUID(),
        title: String,
        body: String,
        tags: [Tag] = [],
        createdAt: Date,
        updatedAt: Date,
        transcript: String? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.tags = tags
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.transcript = transcript
    }

    /// What the list shows when a note has no title yet.
    var displayTitle: String {
        title.isBlank ? "Untitled note" : title.trimmed
    }

    var isEmpty: Bool {
        title.isBlank && body.isBlank
    }
}
