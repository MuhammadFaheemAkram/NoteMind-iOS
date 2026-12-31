//
//  StringTextTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

struct StringTextTests {

    @Test("Blank detection ignores whitespace and newlines")
    func blankDetection() {
        #expect("".isBlank)
        #expect("   \n\t ".isBlank)
        #expect(!" note ".isBlank)
    }

    @Test("The first letter decides where a text starts", arguments: [
        ("نادیہ ke saath", true), ("1. پاس ورڈ", true), ("Nadia کے ساتھ", false), ("नादिया", false), ("12:30", false)
    ])
    func rightToLeft(text: String, isExpected: Bool) {
        #expect(text.startsRightToLeft == isExpected)
    }

    @Test("Snippets flatten newlines into a single line")
    func snippetFlattensNewlines() {
        let body = "Standup notes\n\n  Ship the editor  \nAsk about the API"

        #expect(body.snippet() == "Standup notes Ship the editor Ask about the API")
    }

    @Test("Snippets longer than the limit are clipped with an ellipsis")
    func snippetClipsToLimit() {
        let body = String(repeating: "a", count: 200)

        let result = body.snippet(limit: 20)

        #expect(result.hasSuffix("…"))
        #expect(result.count == 21)
    }

    @Test("Snippets shorter than the limit are returned untouched")
    func shortSnippetIsUnchanged() {
        #expect("Buy milk".snippet(limit: 50) == "Buy milk")
    }
}
