//
//  Streamer.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Turns a finished string into an `AsyncStream` of chunks.
///
/// The on-device engine knows its whole answer immediately — nothing is actually being
/// generated token by token. Chunking it anyway is what lets the UI, the repository and
/// the tests be written against the same interface a real streaming LLM would expose, so
/// swapping the engine later changes no consumer.
///
/// The stream is cancellable: cancelling the consuming task terminates it, which cancels
/// the producing task through `onTermination`, so no work continues after a Stop.
struct Streamer: Sendable {

    /// Pause between chunks. Callers pass this in through `AIRunOptions`; the default is
    /// only used when a `Streamer` is built directly.
    var chunkDelay: Duration = .milliseconds(18)

    /// Words per emitted chunk.
    var wordsPerChunk: Int = 2

    func stream(_ text: String) -> AsyncStream<String> {
        AsyncStream { continuation in
            guard !text.isEmpty else {
                continuation.finish()
                return
            }

            let task = Task {
                for chunk in Self.chunks(of: text, wordsPerChunk: wordsPerChunk) {
                    guard !Task.isCancelled else { break }
                    continuation.yield(chunk)
                    // A cancelled sleep throws, which ends the loop on the next check.
                    try? await Task.sleep(for: chunkDelay)
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Splits on spaces while preserving them, so concatenating every chunk reproduces the
    /// input exactly — a property the tests assert on.
    static func chunks(of text: String, wordsPerChunk: Int) -> [String] {
        guard !text.isEmpty else { return [] }

        // `omittingEmptySubsequences: false` keeps runs of spaces intact, and newlines
        // stay inside their word, so nothing is lost.
        let words = text.split(separator: " ", omittingEmptySubsequences: false)
        let stride = max(1, wordsPerChunk)

        var chunks: [String] = []
        var start = words.startIndex

        while start < words.endIndex {
            let end = min(start + stride, words.endIndex)
            let joined = words[start..<end].joined(separator: " ")
            // Put back the separator `split` consumed ahead of this group.
            chunks.append(start == words.startIndex ? joined : " " + joined)
            start = end
        }

        return chunks
    }
}
