//
//  SummarizerTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// Pure text analysis — no store, no actor, no async.
struct SummarizerTests {

    private let summarizer = Summarizer()

    private let paragraph = """
    The team met to plan the release. We agreed the editor should ship this week, because \
    the editor is the feature users asked for most. Marketing wants a blog post about the \
    release. The office coffee machine is broken again. Shipping the editor also unblocks \
    the summarizer work that depends on the editor.
    """

    @Test("A paragraph produces non-empty key points")
    func producesPoints() {
        let points = summarizer.summarize(paragraph, maxPoints: 3)

        #expect(!points.isEmpty)
        #expect(points.allSatisfy { !$0.isBlank })
    }

    @Test("The point count never exceeds the requested length")
    func respectsLengthSetting() {
        #expect(summarizer.summarize(paragraph, maxPoints: 1).count == 1)
        #expect(summarizer.summarize(paragraph, maxPoints: 3).count == 3)
        #expect(summarizer.summarize(paragraph, maxPoints: 6).count <= 6)
    }

    @Test("Every length setting maps to a distinct budget the summarizer honours")
    func honoursEverySummaryLength() {
        for length in SummaryLength.allCases {
            let points = summarizer.summarize(paragraph, maxPoints: length.maxPoints)
            #expect(points.count <= length.maxPoints)
        }
    }

    @Test("Points are extracted verbatim — nothing is invented")
    func pointsComeFromTheSource() {
        let points = summarizer.summarize(paragraph, maxPoints: 3)

        // Every returned point must appear in the original text.
        for point in points {
            #expect(paragraph.contains(point))
        }
    }

    @Test("Points keep the order they appear in the note")
    func pointsKeepDocumentOrder() {
        let points = summarizer.summarize(paragraph, maxPoints: 3)
        let positions = points.compactMap { paragraph.range(of: $0)?.lowerBound }

        #expect(positions.count == points.count)
        #expect(positions == positions.sorted())
    }

    @Test("Salient sentences beat off-topic ones")
    func ranksBySalience() {
        // "editor" recurs throughout; the coffee machine appears once and is unrelated.
        let points = summarizer.summarize(paragraph, maxPoints: 2)

        #expect(points.contains { $0.localizedStandardContains("editor") })
        #expect(!points.contains { $0.localizedStandardContains("coffee") })
    }

    @Test("A note shorter than the budget is returned whole")
    func shortNoteReturnedWhole() {
        let text = "Buy milk. Call the bank."

        let points = summarizer.summarize(text, maxPoints: 5)

        #expect(points == ["Buy milk.", "Call the bank."])
    }

    @Test("Empty and whitespace-only text produce no points")
    func emptyTextProducesNoPoints() {
        #expect(summarizer.summarize("", maxPoints: 3).isEmpty)
        #expect(summarizer.summarize("   \n\n  ", maxPoints: 3).isEmpty)
    }

    @Test("A zero or negative budget produces no points")
    func nonPositiveBudgetProducesNoPoints() {
        #expect(summarizer.summarize(paragraph, maxPoints: 0).isEmpty)
        #expect(summarizer.summarize(paragraph, maxPoints: -1).isEmpty)
    }

    @Test("Wrapped sentences are flattened onto one line")
    func pointsAreSingleLine() {
        let wrapped = "The release plan\nspans two lines. A second sentence follows. And a third one here."

        let points = summarizer.summarize(wrapped, maxPoints: 3)

        #expect(points.allSatisfy { !$0.contains("\n") })
    }
}
