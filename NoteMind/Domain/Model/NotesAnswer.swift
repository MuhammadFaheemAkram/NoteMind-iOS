//
//  NotesAnswer.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// A note that the server found for a question.
struct NoteSource: Identifiable, Sendable, Equatable {
    /// Its number in the text of the answer, such as [1].
    let number: Int
    /// `nil` when the note is not on this device: it was written on another phone, after the
    /// login here.
    let noteID: UUID?
    let title: String

    var id: Int { number }

    var displayTitle: String { title.isBlank ? "Untitled note" : title.trimmed }
}

/// An answer from all notes, so far.
struct NotesAnswer: Sendable, Equatable {
    let text: String
    /// Only the notes that the text points to. Empty when the notes don't have the answer.
    var sources: [NoteSource] = []
    /// For the rating. `nil` until the end, and when the server could not save the answer.
    var id: String?
}

struct QuestionAndAnswer: Sendable, Equatable {
    let question: String
    let answer: String
}

enum Rating: String, Sendable {
    case up
    case down
}

extension NoteSource {

    /// An AI writes the text. Usually `[1][2]`, sometimes `[1, 2]`, and now and then a wrong
    /// number.
    static func numbers(in text: String) -> Set<Int> {
        Set(text.matches(of: /\[(\d+(?:\s*,\s*\d+)*)\]/).flatMap { match in
            match.1.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        })
    }
}
