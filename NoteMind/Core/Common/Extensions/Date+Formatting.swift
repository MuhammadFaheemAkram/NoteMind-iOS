//
//  Date+Formatting.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

extension Date {
    /// "2h ago", or "now" for something that just changed — used on note cards to show
    /// how recently a note was edited. `dateTimeStyle = .named` is what turns the
    /// just-saved case into "now" instead of the literal "in 0s".
    func relativeDescription(reference: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: self, relativeTo: reference)
    }

    /// "6 Aug 2026 at 21:40"
    var shortDateTime: String {
        formatted(date: .abbreviated, time: .shortened)
    }
}
