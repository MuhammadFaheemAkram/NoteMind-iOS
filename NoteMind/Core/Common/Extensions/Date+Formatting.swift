//
//  Date+Formatting.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

extension Date {
    /// "2 hours ago" — used on note cards to show how recently a note changed.
    func relativeDescription(reference: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: self, relativeTo: reference)
    }

    /// "6 Aug 2026 at 21:40"
    var shortDateTime: String {
        formatted(date: .abbreviated, time: .shortened)
    }
}
