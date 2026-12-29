//
//  TaskMatchingTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

struct TaskMatchingTests {

    private let note = "Login ke liye OTP use karenge. Friday tak API ready karni hai. Logo Bilal se lena hai."

    private func match(_ new: [(String, String?)], _ old: [(String, String?)]) -> [Int?] {
        TaskMatching.match(
            new.map { TaskMatching.Words(text: $0.0, quote: $0.1) },
            with: old.map { TaskMatching.Words(text: $0.0, quote: $0.1) },
            in: note
        )
    }

    @Test("Other words, but quotes that overlap: the same task", arguments: [
        "Friday tak API ready karni hai", "API ready karni hai", "karenge. Friday tak API"
    ])
    func overlaps(quote: String) {
        #expect(match([("Get the API ready", quote)], [("API ready karni hai", "Friday tak API ready karni hai")]) == [0])
    }

    @Test("Quotes next to each other are two tasks")
    func apart() {
        #expect(match([("Logo", "Logo Bilal se lena hai")], [("API", "Friday tak API ready karni hai")]) == [nil])
    }

    @Test("A task from the device has no quote, and is found by its text")
    func device() {
        #expect(match([("Get the API ready", "Friday tak API ready karni hai")], [("friday tak API ready karni hai.", nil)]) == [0])
        #expect(match([("Call Ali", nil)], [("call ali", nil)]) == [0])
        #expect(match([("Call Ali", nil)], [("Call Sara", nil)]) == [nil])
    }

    @Test("Two tasks in one sentence stay two, also in another order")
    func sameQuote() {
        let quote = "Friday tak API ready karni hai"
        #expect(match([("Second", quote), ("First", quote)], [("First", quote), ("Second", quote)]) == [1, 0])
        #expect(match([("A", quote), ("B", quote)], [("First", quote)]) == [0, nil])
    }

    @Test("The closest pair goes first")
    func closest() {
        let whole = "Friday tak API ready karni hai. Logo Bilal se lena hai"
        #expect(match([("Everything", whole), ("API", "API ready karni hai")], [("Ready", "API ready karni hai")]) == [nil, 0])
    }

    @Test("A task shows its day, or the words of the note")
    func dueLabel() throws {
        let day = GeneratedTask(noteID: UUID(), text: "", createdAt: .now, dueText: "Friday tak", dueDay: "2027-03-05")
        #expect(try #require(day.dueLabel).contains("2027"))
        #expect(try #require(day.dueLabel).contains("5"))
        #expect(GeneratedTask(noteID: UUID(), text: "", createdAt: .now, dueText: "jaldi").dueLabel == "Due: jaldi")
        #expect(GeneratedTask(noteID: UUID(), text: "", createdAt: .now, dueText: "x", dueDay: "soon").dueLabel == "Due: x")
        #expect(GeneratedTask(noteID: UUID(), text: "", createdAt: .now).dueLabel == nil)
    }

    @Test("A note was written on the day of the device, not of London")
    func writtenOn() throws {
        let lateEvening = try #require(ServerTime.date(from: "2027-03-03T21:30:00Z"))
        #expect(RemoteAIService.day(of: lateEvening, in: try #require(TimeZone(identifier: "Asia/Karachi"))) == "2027-03-04")
        #expect(RemoteAIService.day(of: lateEvening, in: .gmt) == "2027-03-03")
    }

    @Test("Numbers of sources, however the AI writes them", arguments: [
        ("Yes [1][2].", [1, 2]), ("Yes [1, 3].", [1, 3]), ("No.", []), ("a[x] [12]", [12])
    ] as [(String, [Int])])
    func sourceNumbers(text: String, numbers: [Int]) {
        #expect(NoteSource.numbers(in: text) == Set(numbers))
    }

    @Test("A long note is cut at line ends, and loses no line")
    func pieces() {
        #expect("short\n\nnote".pieces() == ["short\n\nnote"])
        #expect("".pieces() == [""])
        let lines = (1...3_000).map { "Line \($0) of a long note" }.joined(separator: "\n")
        let pieces = lines.pieces()
        #expect(pieces.count > 1)
        #expect(pieces.allSatisfy { $0.count <= 2_000 })
        #expect(pieces.joined(separator: "\n") == lines)
        #expect("one two three".pieces(limit: 8) == ["one two", "three"])
        #expect("ایک👨‍👩‍👧👨‍👩‍👧👨‍👩‍👧".pieces(limit: 4) == ["ایک👨‍👩‍👧", "👨‍👩‍👧👨‍👩‍👧"])
    }

    @Test("Times keep their fraction, and nonsense is no time")
    func times() throws {
        let whole = try #require(ServerTime.date(from: "2027-03-03T10:15:00Z"))
        #expect(try #require(ServerTime.date(from: "2027-03-03T10:15:00.250000Z")).timeIntervalSince(whole) == 0.25)
        #expect(ServerTime.date(from: ServerTime.string(from: whole)) == whole)
        #expect(ServerTime.date(from: "yesterday") == nil)
    }
}
