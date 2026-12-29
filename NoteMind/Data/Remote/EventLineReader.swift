//
//  EventLineReader.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// Cuts a stream of bytes into the events the server sends: `data: `, then JSON, then a
/// line end.
///
/// `URLSession.AsyncBytes.lines` looks like the obvious tool, and is wrong here: it also ends
/// a line at characters such as U+2028, which may stand inside the text of an answer. And
/// bytes are only decoded once a line is complete, because a network can cut a letter in half.
struct EventLineReader {

    private static let prefix = Data("data: ".utf8)
    private var line = Data()

    /// Takes one byte, and gives an event when that byte completed one.
    mutating func read(_ byte: UInt8) throws -> StreamEventDTO? {
        guard byte == UInt8(ascii: "\n") else {
            line.append(byte)
            return nil
        }
        defer { line.removeAll(keepingCapacity: true) }
        guard line.starts(with: Self.prefix) else { return nil }
        return try ServerJSON.decode(StreamEventDTO.self, from: Data(line.dropFirst(Self.prefix.count)))
    }
}
