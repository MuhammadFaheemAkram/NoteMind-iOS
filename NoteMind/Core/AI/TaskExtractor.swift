//
//  TaskExtractor.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import NaturalLanguage

/// Finds action items in a note, on-device.
///
/// Three signals, strongest first:
///
/// 1. **Checkbox lines** — `- [ ] Buy milk`. Unambiguous; always a task. `- [x]` items are
///    skipped, because the writer has already marked them done.
/// 2. **Marker words** — `TODO:`, `FIXME:`, `Action item:`, or an opener like "need to",
///    "remember to", "make sure to".
/// 3. **Imperative mood** — a sentence whose first word is a base-form verb.
///    "Ship the editor" is a task; "We agreed to ship the editor" is not.
///
/// Signal 3 is where `NaturalLanguage` earns its place. Tagging the first word as a verb is
/// not enough on its own — "Meeting ran long" also starts with something a tagger may call a
/// verb. The extra condition is that the word must equal its own lemma, which is true of
/// base-form imperatives ("ship" → "ship") and false of inflected forms ("meeting" → "meet",
/// "went" → "go"). That one check removes most false positives.
///
/// Stateless and `Sendable`; taggers are created per call.
struct TaskExtractor: Sendable {

    /// Hard cap so a pathological note can't produce hundreds of rows.
    private static let maxTasks = 25

    private static let markerPrefixes = [
        "todo:", "todo -", "todo ", "to-do:", "to do:",
        "fixme:", "fixme ", "action item:", "action:", "ai:"
    ]

    private static let actionOpeners = [
        "need to ", "needs to ", "needed to ",
        "remember to ", "don't forget to ", "dont forget to ",
        "make sure to ", "make sure ", "must ", "should ",
        "follow up ", "follow-up ", "chase ", "have to "
    ]

    private static let bulletMarkers: [Character] = ["-", "*", "•", "–", "—"]

    func extractTasks(from text: String) -> [String] {
        var results: [String] = []
        var seen: Set<String> = []

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine).trimmed
            guard !line.isEmpty else { continue }

            for candidate in Self.candidates(in: line) {
                guard let task = Self.normalise(candidate) else { continue }
                let key = task.lowercased()
                guard seen.insert(key).inserted else { continue }
                results.append(task)
                if results.count >= Self.maxTasks { return results }
            }
        }

        return results
    }

    // MARK: - Candidate detection

    private static func candidates(in line: String) -> [String] {
        switch checkboxState(of: line) {
        case .checked:
            // Already done — the writer doesn't need it tracked again.
            return []
        case .unchecked(let remainder):
            return remainder.isBlank ? [] : [remainder]
        case .none:
            break
        }

        // A plain bullet is a formatting choice, not a promise of action, so its content
        // still has to look like a task.
        let content = strippedBullet(line)
        return Summarizer.sentences(in: content).filter(isActionable)
    }

    private enum CheckboxState {
        case checked
        case unchecked(remainder: String)
        case none
    }

    private static func checkboxState(of line: String) -> CheckboxState {
        var rest = Substring(line)

        if let first = rest.first, bulletMarkers.contains(first) {
            rest = rest.dropFirst()
            while let first = rest.first, first == " " { rest = rest.dropFirst() }
        }

        guard rest.first == "[" else { return .none }
        rest = rest.dropFirst()

        let marker = rest.prefix(while: { $0 != "]" })
        guard rest.dropFirst(marker.count).first == "]" else { return .none }
        rest = rest.dropFirst(marker.count + 1)

        let flag = String(marker).trimmed.lowercased()
        if flag == "x" || flag == "✓" {
            return .checked
        }
        guard flag.isEmpty else { return .none }
        return .unchecked(remainder: String(rest).trimmed)
    }

    private static func strippedBullet(_ line: String) -> String {
        guard let first = line.first, bulletMarkers.contains(first) else { return line }
        return String(line.dropFirst()).trimmed
    }

    // MARK: - Actionability

    static func isActionable(_ sentence: String) -> Bool {
        let trimmed = sentence.trimmed
        guard trimmed.count > 2 else { return false }

        // A question asks; it doesn't instruct.
        guard !trimmed.hasSuffix("?") else { return false }

        let lowered = trimmed.lowercased()
        if markerPrefixes.contains(where: lowered.hasPrefix) { return true }
        if actionOpeners.contains(where: lowered.hasPrefix) { return true }

        return startsWithImperativeVerb(trimmed)
    }

    private static func startsWithImperativeVerb(_ sentence: String) -> Bool {
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = sentence

        var isImperative = false
        tagger.enumerateTags(
            in: sentence.startIndex..<sentence.endIndex,
            unit: .word,
            scheme: .lexicalClass,
            options: [.omitPunctuation, .omitWhitespace, .omitOther]
        ) { tag, range in
            if tag == .verb {
                let word = String(sentence[range]).lowercased()
                let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue.lowercased()
                // Base form ⇒ imperative. Inflected ⇒ it's describing, not instructing.
                isImperative = (lemma == nil || lemma == word)
            }
            return false // only the first word matters
        }

        // A bare verb on its own ("Ship.") is noise, not a task.
        return isImperative && sentence.split(separator: " ").count >= 2
    }

    // MARK: - Cleanup

    /// Strips marker words and trailing punctuation, then sentence-cases the result.
    static func normalise(_ candidate: String) -> String? {
        var text = Summarizer.tidy(candidate)

        if let prefix = markerPrefixes.first(where: { text.lowercased().hasPrefix($0) }) {
            text = String(text.dropFirst(prefix.count)).trimmed
        }
        while let first = text.first, bulletMarkers.contains(first) {
            text = String(text.dropFirst()).trimmed
        }
        while let last = text.last, last == "." || last == ";" || last == "," {
            text = String(text.dropLast()).trimmed
        }

        guard !text.isBlank, text.count > 2 else { return nil }
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
