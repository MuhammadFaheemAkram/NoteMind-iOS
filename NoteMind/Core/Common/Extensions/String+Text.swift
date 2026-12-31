//
//  String+Text.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isBlank: Bool {
        trimmed.isEmpty
    }

    /// The first `limit` Unicode code points, which is how the server counts. `prefix` would
    /// count an emoji of five as one.
    func prefix(codePoints limit: Int) -> String {
        guard unicodeScalars.count > limit else { return self }
        return String(String.UnicodeScalarView(unicodeScalars.prefix(limit)))
    }

    /// Whether the first letter is an Arabic one, as in Urdu.
    var startsRightToLeft: Bool {
        guard let first = unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return false }
        return (0x0590...0x08FF).contains(first.value)
            || (0xFB1D...0xFDFF).contains(first.value)
            || (0xFE70...0xFEFF).contains(first.value)
    }

    /// The engines separate their items with newlines.
    var nonEmptyLines: [String] {
        split(whereSeparator: \.isNewline).map { String($0).trimmed }.filter { !$0.isEmpty }
    }

    /// Pieces of at most `limit` characters, cut at the end of a line if there is one.
    /// The character at each cut is left out: the pieces are shown below each other.
    func pieces(limit: Int = 2_000) -> [String] {
        var pieces: [String] = []
        var rest = self[...]
        while let end = rest.index(rest.startIndex, offsetBy: limit, limitedBy: rest.endIndex), end < rest.endIndex {
            let head = rest[..<end]
            let cut = head.lastIndex(where: \.isNewline) ?? head.lastIndex(where: \.isWhitespace)
            if let cut, cut > rest.startIndex {
                pieces.append(String(rest[..<cut]))
                rest = rest[rest.index(after: cut)...]
            } else {
                pieces.append(String(head))
                rest = rest[end...]
            }
        }
        return pieces + [String(rest)]
    }

    /// Collapses newlines and clips to `limit` characters for list previews.
    func snippet(limit: Int = 120) -> String {
        let flattened = nonEmptyLines.joined(separator: " ")
        guard flattened.count > limit else { return flattened }
        return String(flattened.prefix(limit)).trimmed + "…"
    }
}
