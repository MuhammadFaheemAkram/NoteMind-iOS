//
//  NoteQATests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

struct NoteQATests {

    private let qa = NoteQA()

    private let note = """
    We agreed to ship the editor this week, because the editor is what users asked for most.
    Marketing will publish a blog post about the release on Friday.
    The summarizer runs entirely on device, so nothing is uploaded.
    Priya owns the migration note for the schema change.
    """

    // MARK: - Grounded answers

    @Test("A question about something the note covers is answered from the note")
    func answersFromTheNote() {
        let answer = qa.answer(to: "When does the editor ship?", in: note)

        #expect(answer.localizedStandardContains("editor"))
        #expect(answer != NoteQA.notFoundMessage)
    }

    @Test("Every answer is made of the note's own sentences")
    func answersAreVerbatim() {
        let questions = [
            "When does the editor ship?",
            "Who owns the migration note?",
            "What is marketing doing?"
        ]

        let noteSentences = Summarizer.sentences(in: note).map(Summarizer.tidy)

        for question in questions {
            let answer = qa.answer(to: question, in: note)
            #expect(answer != NoteQA.notFoundMessage, "expected a match for \(question)")

            // The answer must be exactly some of the note's own sentences, joined —
            // nothing added, nothing reworded.
            let used = noteSentences.filter { answer.contains($0) }
            #expect(!used.isEmpty, "no source sentence found in the answer to \(question)")
            #expect(used.joined(separator: " ") == answer, "answer to \(question) contains text not in the note")
        }
    }

    @Test("The answer picks the sentence that actually mentions the subject")
    func picksTheRelevantSentence() {
        let answer = qa.answer(to: "Who owns the migration note?", in: note)

        #expect(answer.localizedStandardContains("Priya"))
    }

    @Test("Rare words outrank common ones when choosing a sentence")
    func weightsRareTerms() {
        // "editor" appears twice in one sentence and nowhere else; "week" is equally rare.
        let answer = qa.answer(to: "Tell me about marketing and the blog post", in: note)

        #expect(answer.localizedStandardContains("Marketing"))
        #expect(!answer.localizedStandardContains("Priya"))
    }

    @Test("An answer quotes at most the configured number of sentences")
    func respectsSentenceBudget() {
        let narrow = NoteQA(maxSentences: 1)

        let answer = narrow.answer(to: "What about the editor, marketing, the summarizer and Priya?", in: note)

        #expect(Summarizer.sentences(in: answer).count == 1)
    }

    @Test("Multiple matched sentences read in the note's order")
    func keepsDocumentOrder() {
        let answer = qa.answer(to: "What about the editor and the summarizer?", in: note)
        let positions = Summarizer.sentences(in: answer).compactMap { note.range(of: $0)?.lowerBound }

        #expect(positions.count > 1)
        #expect(positions == positions.sorted())
    }

    // MARK: - Not found

    @Test("A question the note doesn't cover says so instead of guessing", .enabled(if: LanguageAssets.areInstalled))
    func saysWhenNothingMatches() {
        #expect(qa.answer(to: "What is our Kubernetes cluster budget?", in: note) == NoteQA.notFoundMessage)
    }

    @Test("A question with no content words can't be answered", .enabled(if: LanguageAssets.areInstalled))
    func handlesContentlessQuestion() {
        #expect(qa.answer(to: "What is it?", in: note) == NoteQA.notFoundMessage)
        #expect(qa.answer(to: "?", in: note) == NoteQA.notFoundMessage)
        #expect(qa.answer(to: "", in: note) == NoteQA.notFoundMessage)
    }

    @Test("Auxiliary verbs alone don't count as a match")
    func ignoresAuxiliaries() {
        // "is"/"are"/"does" appear throughout, but carry no topic meaning.
        #expect(qa.answer(to: "Does it?", in: note) == NoteQA.notFoundMessage)
    }

    @Test("An empty note reports that there's nothing to read")
    func handlesEmptyNote() {
        #expect(qa.answer(to: "When does the editor ship?", in: "") == NoteQA.emptyNoteMessage)
        #expect(qa.answer(to: "When does the editor ship?", in: "   \n ") == NoteQA.emptyNoteMessage)
    }

    // MARK: - Linguistics

    @Test("Matching folds inflections, so \"shipping\" finds \"ship\"")
    func matchesAcrossInflections() {
        let answer = qa.answer(to: "What are we shipping?", in: note)

        #expect(answer.localizedStandardContains("ship"))
        #expect(answer != NoteQA.notFoundMessage)
    }

    @Test("Query terms drop auxiliaries and keep topic words")
    func queryTermExtraction() {
        let terms = NoteQA.queryTerms(in: "When does the editor ship?")

        #expect(terms.contains("editor"))
        #expect(terms.contains("ship"))
        #expect(!terms.contains("do"))
        #expect(!terms.contains("does"))
    }
}
