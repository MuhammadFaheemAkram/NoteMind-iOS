//
//  Summarizer.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import NaturalLanguage

/// Extractive summarization, entirely on-device.
///
/// "Extractive" means it never writes a new sentence — it ranks the note's own sentences
/// by how much of the note's vocabulary they carry, and returns the best ones in their
/// original order. That is a real, if modest, NLP technique, and it has a property a
/// language model does not: it cannot invent anything the note does not say.
///
/// The scoring is classic term-frequency salience, with Apple's `NaturalLanguage` doing
/// the linguistics — sentence segmentation, part-of-speech tagging and lemmatisation, so
/// "ships", "shipped" and "shipping" all count toward "ship".
///
/// Stateless and `Sendable`: `NLTagger` is neither, so taggers are created inside each
/// call rather than stored.
struct Summarizer: Sendable {

    /// Word classes that carry topic meaning. Articles, prepositions and pronouns are
    /// excluded — they are frequent in every sentence and so tell you nothing about which
    /// sentence matters.
    private static let contentClasses: Set<NLTag> = [.noun, .verb, .adjective, .otherWord]

    private static let taggerOptions: NLTagger.Options = [
        .omitPunctuation, .omitWhitespace, .omitOther
    ]

    /// - Returns: up to `maxPoints` sentences from `text`, in document order. Empty when
    ///   there is nothing to work with.
    func summarize(_ text: String, maxPoints: Int) -> [String] {
        guard maxPoints > 0 else { return [] }

        let sentences = Self.sentences(in: text)
        guard !sentences.isEmpty else { return [] }

        // Fewer sentences than we're allowed to return: the note *is* the summary.
        guard sentences.count > maxPoints else {
            return sentences.map(Self.tidy)
        }

        let frequencies = Self.lemmaFrequencies(in: text)

        let ranked = sentences.enumerated()
            .map { (position: $0.offset, text: $0.element, score: Self.score($0.element, frequencies: frequencies)) }
            .sorted { $0.score > $1.score }
            .prefix(maxPoints)

        // Restore reading order — a summary that jumps around is harder to follow than
        // one that follows the note.
        return ranked
            .sorted { $0.position < $1.position }
            .map { Self.tidy($0.text) }
    }

    // MARK: - Linguistics

    static func sentences(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex)
            .map { String(text[$0]).trimmed }
            .filter { !$0.isEmpty }
    }

    /// How often each content lemma appears across the whole note.
    private static func lemmaFrequencies(in text: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        forEachContentWord(in: text) { _, lemma in
            counts[lemma, default: 0] += 1
        }
        return counts
    }

    private static func score(_ sentence: String, frequencies: [String: Int]) -> Double {
        var lemmaCount = 0
        var total = 0
        forEachContentWord(in: sentence) { _, lemma in
            lemmaCount += 1
            total += frequencies[lemma] ?? 0
        }
        guard lemmaCount > 0 else { return 0 }

        // Divide by √length rather than length: long sentences genuinely do carry more
        // information, but not proportionally more, and undamped totals would just pick
        // the longest sentences every time.
        return Double(total) / Double(lemmaCount).squareRoot()
    }

    /// The lemmas of `text`'s topic-carrying words, used for frequency scoring.
    static func contentLemmas(in text: String) -> [String] {
        var lemmas: [String] = []
        forEachContentWord(in: text) { _, lemma in lemmas.append(lemma) }
        return lemmas
    }

    /// Lemma **and** lowercased surface form for every content word.
    ///
    /// `NoteQA` matches on this rather than lemmas alone, because a word's lemma depends on
    /// how it was parsed: "Marketing will publish…" reads as a noun (lemma "marketing")
    /// while "What is marketing doing?" reads as a verb (lemma "market"). Lemma-only
    /// matching misses that pair entirely. Indexing both forms costs nothing and removes a
    /// whole class of false negative.
    static func contentTerms(in text: String) -> Set<String> {
        var terms: Set<String> = []
        forEachContentWord(in: text) { word, lemma in
            terms.insert(word)
            terms.insert(lemma)
        }
        return terms
    }

    private static func forEachContentWord(in text: String, _ body: (_ word: String, _ lemma: String) -> Void) {
        guard !text.isEmpty else { return }
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = text

        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex,
            unit: .word,
            scheme: .lexicalClass,
            options: taggerOptions
        ) { tag, range in
            guard let tag, contentClasses.contains(tag) else { return true }
            let word = String(text[range]).lowercased()
            let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue
            body(word, (lemma ?? word).lowercased())
            return true
        }
    }

    /// Key points render as single-line bullets, so any internal wrapping is collapsed.
    static func tidy(_ sentence: String) -> String {
        sentence
            .split(whereSeparator: { $0.isNewline || $0 == "\t" })
            .map { String($0).trimmed }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
