//
//  SearchNotesUseCase.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Filters an already-observed note list by free text and/or a tag.
///
/// This runs in memory rather than as a SwiftData predicate on purpose: the library
/// is local and small, the notes list is already streaming from the repository, and
/// filtering an array keeps the single reactive source of truth intact instead of
/// firing a fetch per keystroke. It also makes search a pure function — the tests
/// need no store at all. A predicate-backed `search()` on the repository is the
/// swap if a library ever grows past what's comfortable to hold in memory.
struct SearchNotesUseCase: Sendable {

    func callAsFunction(notes: [Note], query: String, tagID: UUID?) -> [Note] {
        var results = notes

        if let tagID {
            results = results.filter { note in
                note.tags.contains { $0.id == tagID }
            }
        }

        let trimmedQuery = query.trimmed
        guard !trimmedQuery.isEmpty else { return results }

        // `localizedStandardContains` is the case- and diacritic-insensitive
        // comparison Finder uses, which is what a user expects from search.
        //
        // Tag names are searched as well as the text: typing "work" should find work notes
        // whether the word is in the body or only on the label.
        return results.filter { note in
            note.title.localizedStandardContains(trimmedQuery)
                || note.body.localizedStandardContains(trimmedQuery)
                || note.tags.contains { $0.name.localizedStandardContains(trimmedQuery) }
        }
    }
}
