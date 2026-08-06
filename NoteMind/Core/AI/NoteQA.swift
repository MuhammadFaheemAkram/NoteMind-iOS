//
//  NoteQA.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Answers a question **from a single note**, on-device.
///
/// This is retrieval, not generation. The question is reduced to its content lemmas, every
/// sentence in the note is scored by how much of that vocabulary it carries, and the best
/// sentences are returned as the answer. Rare words count for more than common ones, via a
/// standard inverse-document-frequency weighting over the note's own sentences.
///
/// The consequence worth stating plainly: **it cannot answer anything the note does not
/// say.** When nothing matches, it says so rather than guessing. That is not a safety
/// feature bolted on afterwards — it falls out of the fact that the only text it can emit
/// is text the note already contains.
struct NoteQA: Sendable {

    /// How many sentences an answer may quote.
    var maxSentences: Int = 3

    static let notFoundMessage = "I couldn't find anything about that in this note. Try asking about something it mentions."

    static let emptyNoteMessage = "This note doesn't have anything to read yet."

    /// Words that survive part-of-speech filtering but carry no topic meaning in a
    /// question — auxiliaries, and the verbs people use to address the assistant itself.
    /// Surface forms as well as lemmas, since both are indexed.
    private static let ignoredTerms: Set<String> = [
        "be", "is", "are", "was", "were", "am", "been", "being",
        "do", "does", "did", "doing", "have", "has", "had", "having",
        "can", "could", "will", "would", "shall", "should", "may", "might", "must",
        "say", "says", "said", "tell", "tells", "told", "know", "knows",
        "mention", "mentions", "note", "notes", "get", "gets",
        "there", "thing", "things", "something", "anything"
    ]

    /// `true` when `text` is one of the engine's own messages rather than the note's
    /// words. The UI uses this to withhold the "grounded in this note" attribution, which
    /// would otherwise be claimed for a sentence the note never contained.
    static func isFallback(_ text: String) -> Bool {
        text == notFoundMessage || text == emptyNoteMessage
    }

    func answer(to question: String, in text: String) -> String {
        let sentences = Summarizer.sentences(in: text)
        guard !sentences.isEmpty else { return Self.emptyNoteMessage }

        let queryTerms = Self.queryTerms(in: question)
        guard !queryTerms.isEmpty else { return Self.notFoundMessage }

        let sentenceTerms = sentences.map { Summarizer.contentTerms(in: $0) }
        let weights = Self.inverseDocumentFrequencies(for: queryTerms, across: sentenceTerms)

        let matches = sentenceTerms.enumerated()
            .map { index, terms in
                (position: index, score: queryTerms.reduce(0.0) { total, term in
                    terms.contains(term) ? total + (weights[term] ?? 0) : total
                })
            }
            .filter { $0.score > 0 }

        guard !matches.isEmpty else { return Self.notFoundMessage }

        // Best matches by score, then read back in the order the note tells them.
        return matches
            .sorted { $0.score > $1.score }
            .prefix(maxSentences)
            .sorted { $0.position < $1.position }
            .map { Summarizer.tidy(sentences[$0.position]) }
            .joined(separator: " ")
    }

    // MARK: - Scoring

    static func queryTerms(in question: String) -> Set<String> {
        Summarizer.contentTerms(in: question).subtracting(ignoredTerms)
    }

    /// A term appearing in every sentence tells you nothing about which one to pick; a term
    /// appearing once is highly diagnostic. This is the standard smoothed IDF, computed over
    /// the note's sentences rather than a corpus.
    private static func inverseDocumentFrequencies(
        for terms: Set<String>,
        across sentenceTerms: [Set<String>]
    ) -> [String: Double] {
        let total = Double(sentenceTerms.count)
        var weights: [String: Double] = [:]
        for term in terms {
            let containing = Double(sentenceTerms.filter { $0.contains(term) }.count)
            weights[term] = log(1 + total / (1 + containing))
        }
        return weights
    }
}
