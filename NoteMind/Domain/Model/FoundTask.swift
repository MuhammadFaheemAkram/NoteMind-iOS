//
//  FoundTask.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// One thing to do, as an engine found it in a note, before it is saved.
struct FoundTask: Sendable, Equatable {
    let text: String
    /// An exact part of the note. Only the real AI gives one.
    var quote: String?
    /// The words of the note, such as "by Friday".
    var dueText: String?
    /// A day such as "2027-03-05". Only there when the words mean one exact day.
    var dueDay: String?
}

struct FoundTasks: Sendable, Equatable {
    let tasks: [FoundTask]
    /// `nil` when nothing was found: then there was no answer to have a source.
    let source: AnswerSource?
}

/// Finds out which new task is which old one.
///
/// The real AI words a task differently every time, and a quote can be a little shorter or
/// longer. So two tasks are the same when their quotes overlap in the note. The engine on the
/// device gives no quote, but its text is usually a part of the note, and that works too.
enum TaskMatching {

    struct Words {
        let text: String
        let quote: String?
    }

    /// For every new task the position of its old one, or `nil`. No old task is used twice, and
    /// the closest pairs go first: one sentence can have two tasks with the same quote.
    static func match(_ new: [Words], with old: [Words], in note: String) -> [Int?] {
        let newRanges = new.map { range(of: $0, in: note) }
        let oldRanges = old.map { range(of: $0, in: note) }

        var pairs: [(new: Int, old: Int, closeness: Double)] = []
        for (newIndex, newWords) in new.enumerated() {
            for (oldIndex, oldWords) in old.enumerated() {
                let closeness = newWords.text.lowercased() == oldWords.text.lowercased()
                    ? 2
                    : overlap(newRanges[newIndex], oldRanges[oldIndex])
                if closeness > 0 { pairs.append((newIndex, oldIndex, closeness)) }
            }
        }
        pairs.sort { ($1.closeness, $0.new, $0.old) < ($0.closeness, $1.new, $1.old) }

        var matches = [Int?](repeating: nil, count: new.count)
        var used = Set<Int>()
        for pair in pairs where matches[pair.new] == nil && !used.contains(pair.old) {
            matches[pair.new] = pair.old
            used.insert(pair.old)
        }
        return matches
    }

    static func isInNote(_ words: Words, note: String) -> Bool {
        range(of: words, in: note) != nil
    }

    private static func range(of words: Words, in note: String) -> NSRange? {
        let range = (note as NSString).range(of: words.quote ?? words.text, options: .caseInsensitive)
        return range.location == NSNotFound || range.length == 0 ? nil : range
    }

    /// From 0 for apart to 1 for the same.
    private static func overlap(_ first: NSRange?, _ second: NSRange?) -> Double {
        guard let first, let second else { return 0 }
        return Double(NSIntersectionRange(first, second).length) / Double(NSUnionRange(first, second).length)
    }
}
