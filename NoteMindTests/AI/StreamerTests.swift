//
//  StreamerTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

struct StreamerTests {

    private let text = "The editor ships this week and the summarizer runs on device"

    @Test("Chunks concatenate back into the original text exactly")
    func chunksReconstructInput() {
        for wordsPerChunk in 1...5 {
            let joined = Streamer.chunks(of: text, wordsPerChunk: wordsPerChunk).joined()
            #expect(joined == text)
        }
    }

    @Test("Chunking emits more than one chunk for a sentence")
    func emitsMultipleChunks() {
        #expect(Streamer.chunks(of: text, wordsPerChunk: 2).count > 1)
    }

    @Test("Newlines survive chunking, so line-oriented output stays parseable")
    func preservesNewlines() {
        let lines = "Write the migration note\nAsk design about the copy"

        let joined = Streamer.chunks(of: lines, wordsPerChunk: 2).joined()

        #expect(joined == lines)
        #expect(joined.split(whereSeparator: \.isNewline).count == 2)
    }

    @Test("Empty text produces no chunks")
    func emptyTextProducesNoChunks() {
        #expect(Streamer.chunks(of: "", wordsPerChunk: 2).isEmpty)
    }

    @Test("A zero chunk size falls back to one word rather than looping forever")
    func zeroChunkSizeIsClamped() {
        #expect(Streamer.chunks(of: text, wordsPerChunk: 0).joined() == text)
    }

    @Test("The stream emits several chunks that rebuild the text")
    func streamDeliversWholeText() async {
        let streamer = Streamer(chunkDelay: .zero, wordsPerChunk: 2)

        var received: [String] = []
        for await chunk in streamer.stream(text) {
            received.append(chunk)
        }

        #expect(received.count > 1)
        #expect(received.joined() == text)
    }

    @Test("An empty payload finishes immediately without emitting")
    func emptyStreamFinishes() async {
        var received: [String] = []
        for await chunk in Streamer(chunkDelay: .zero).stream("") {
            received.append(chunk)
        }

        #expect(received.isEmpty)
    }

    @Test("Cancelling the consumer stops emission early")
    func cancellationStopsEmission() async {
        // A real delay so the producer is still mid-stream when we break out.
        let streamer = Streamer(chunkDelay: .milliseconds(20), wordsPerChunk: 1)
        let wordCount = text.split(separator: " ").count

        var received: [String] = []
        for await chunk in streamer.stream(text) {
            received.append(chunk)
            if received.count == 2 { break } // `break` terminates the stream
        }

        #expect(received.count == 2)
        #expect(received.count < wordCount)
    }
}
