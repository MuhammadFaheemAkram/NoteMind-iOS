//
//  SearchNotesUseCaseTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// Search is a pure function over an array, so it needs no store and no actor.
struct SearchNotesUseCaseTests {

    private let search = SearchNotesUseCase()

    private let work = Tag(name: "Work", colorHex: "#5B6CF0")
    private let ideas = Tag(name: "Ideas", colorHex: "#2FB673")

    private var notes: [Note] {
        [
            TestFactory.note(title: "Sprint planning", body: "Ship the editor this week.", tags: [work]),
            TestFactory.note(title: "Reading list", body: "Structured concurrency talk.", tags: [ideas]),
            TestFactory.note(title: "Café notes", body: "Espresso machine repair.", tags: [work, ideas])
        ]
    }

    @Test("An empty query returns everything")
    func emptyQueryReturnsAll() {
        #expect(search(notes: notes, query: "", tagID: nil).count == 3)
    }

    @Test("A whitespace-only query is treated as empty")
    func whitespaceQueryReturnsAll() {
        #expect(search(notes: notes, query: "   ", tagID: nil).count == 3)
    }

    @Test("Search matches the title")
    func matchesTitle() {
        let results = search(notes: notes, query: "sprint", tagID: nil)

        #expect(results.map(\.title) == ["Sprint planning"])
    }

    @Test("Search matches the body as well as the title")
    func matchesBody() {
        let results = search(notes: notes, query: "concurrency", tagID: nil)

        #expect(results.map(\.title) == ["Reading list"])
    }

    @Test("Search ignores case and diacritics")
    func ignoresCaseAndDiacritics() {
        #expect(search(notes: notes, query: "SHIP", tagID: nil).count == 1)
        #expect(search(notes: notes, query: "cafe", tagID: nil).count == 1)
    }

    @Test("A query that matches nothing returns nothing")
    func noMatchesReturnsEmpty() {
        #expect(search(notes: notes, query: "kubernetes", tagID: nil).isEmpty)
    }

    @Test("Filtering by tag keeps only notes carrying that tag")
    func filtersByTag() {
        let results = search(notes: notes, query: "", tagID: ideas.id)

        #expect(results.map(\.title) == ["Reading list", "Café notes"])
    }

    @Test("Query and tag filter apply together")
    func combinesQueryAndTag() {
        let results = search(notes: notes, query: "espresso", tagID: work.id)

        #expect(results.map(\.title) == ["Café notes"])
    }

    @Test("A tag filter that excludes the query match returns nothing")
    func conflictingFiltersReturnEmpty() {
        #expect(search(notes: notes, query: "sprint", tagID: ideas.id).isEmpty)
    }

    @Test("Search matches a tag's name, not just the text")
    func matchesTagName() {
        let results = search(notes: notes, query: "ideas", tagID: nil)

        // Neither note's title or body contains "ideas" — only the tag does.
        #expect(results.map(\.title) == ["Reading list", "Café notes"])
    }

    @Test("A tag-name match is case-insensitive like the rest of search")
    func tagNameMatchIgnoresCase() {
        #expect(search(notes: notes, query: "WORK", tagID: nil).count == 2)
    }

    @Test("Search preserves the order it was given")
    func preservesOrder() {
        let results = search(notes: notes, query: "e", tagID: nil)

        #expect(results.map(\.title) == notes.filter { $0.title.localizedStandardContains("e") || $0.body.localizedStandardContains("e") }.map(\.title))
    }
}
