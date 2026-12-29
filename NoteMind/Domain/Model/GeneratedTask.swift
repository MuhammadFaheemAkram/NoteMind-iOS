//
//  GeneratedTask.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// An action item the assistant found in a note. "Generated" rather than "Task" because
/// the user never types these directly — they come out of a note's text.
struct GeneratedTask: Identifiable, Sendable, Equatable {
    let id: UUID
    let noteID: UUID
    var text: String
    var isDone: Bool
    let createdAt: Date

    /// The words of the note about when, such as "by Friday".
    var dueText: String?
    /// A day such as "2027-03-05", without a time zone: a deadline doesn't move when the user does.
    var dueDay: String?

    init(
        id: UUID = UUID(),
        noteID: UUID,
        text: String,
        isDone: Bool = false,
        createdAt: Date,
        dueText: String? = nil,
        dueDay: String? = nil
    ) {
        self.id = id
        self.noteID = noteID
        self.text = text
        self.isDone = isDone
        self.createdAt = createdAt
        self.dueText = dueText
        self.dueDay = dueDay
    }

    /// The day if there is one, and otherwise the words of the note.
    var dueLabel: String? {
        if let day = dueDay.flatMap(Self.date(ofDay:)) {
            return "Due " + day.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        }
        return dueText.map { "Due: \($0)" }
    }

    private static func date(ofDay day: String) -> Date? {
        guard let parts = day.wholeMatch(of: /(\d{4})-(\d\d)-(\d\d)/),
              let year = Int(parts.1), let month = Int(parts.2), let number = Int(parts.3)
        else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        // Noon exists on every day. Midnight doesn't, where the clocks change at night.
        return calendar.date(from: DateComponents(year: year, month: month, day: number, hour: 12))
    }
}
