//
//  FakeAIService.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The default `AIService`: everything runs on this device, from the note's own text.
///
/// "Fake" refers to the *illusion of a language model*, not to fake data — the analysis is
/// real, it just isn't generative. `Summarizer`, `TaskExtractor` and `NoteQA` do the work;
/// `Streamer` delivers it in chunks so consumers see the same interface a networked model
/// would give them.
///
/// `nonisolated` and `Sendable`: the analysis is pure CPU work over a `Sendable` `Note`, so
/// it runs off the main actor and leaves the UI responsive.
struct FakeAIService: AIService {

    var summarizer = Summarizer()
    var taskExtractor = TaskExtractor()
    var noteQA = NoteQA()
    var wordsPerChunk: Int = 2

    /// Flip to exercise the error paths without editing call sites (conventions §4).
    private let shouldThrowError = false

    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream {
        guard !shouldThrowError else {
            return AIStream { $0.finish(throwing: AppError.ai("Simulated failure.")) }
        }
        let streamer = Streamer(chunkDelay: options.chunkDelay, wordsPerChunk: wordsPerChunk)
        let chunks = streamer.stream(compose(capability, for: note))
        return AIStream { continuation in
            let task = Task {
                for await chunk in chunks {
                    continuation.yield(AIPiece(text: chunk, source: .onDevice))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Produces the whole answer up front. Line-oriented capabilities join their items with
    /// newlines; `AIRepository` splits them back out. `ask` returns prose.
    private func compose(_ capability: AICapability, for note: Note) -> String {
        switch capability {
        case .summarize(let maxPoints):
            return summarizer
                .summarize(note.body, maxPoints: maxPoints)
                .joined(separator: "\n")

        case .extractTasks:
            return taskExtractor
                .extractTasks(from: note.body)
                .joined(separator: "\n")

        case .ask(let question):
            return noteQA.answer(to: question, in: note.body)
        }
    }
}
