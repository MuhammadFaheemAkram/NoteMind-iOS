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

    /// Collapses newlines and clips to `limit` characters for list previews.
    func snippet(limit: Int = 120) -> String {
        let flattened = split(whereSeparator: \.isNewline)
            .map { String($0).trimmed }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard flattened.count > limit else { return flattened }
        return String(flattened.prefix(limit)).trimmed + "…"
    }
}
