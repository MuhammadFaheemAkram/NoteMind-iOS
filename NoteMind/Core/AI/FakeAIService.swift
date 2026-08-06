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
/// real, it just isn't generative. `Summarizer` and `TaskExtractor` do the work;
/// `Streamer` delivers it in chunks so consumers see the same interface a networked model
/// would give them.
///
/// `nonisolated` and `Sendable`: the analysis is pure CPU work over a `Sendable` `Note`, so
/// it runs off the main actor and leaves the UI responsive.
struct FakeAIService: AIService {

    var summarizer = Summarizer()
    var taskExtractor = TaskExtractor()
    var streamer = Streamer()

    /// Flip to exercise the error paths without editing call sites (conventions §4).
    private let shouldThrowError = false

    func run(_ capability: AICapability, on note: Note) -> AsyncStream<String> {
        guard !shouldThrowError else {
            return AsyncStream { $0.finish() }
        }
        return streamer.stream(compose(capability, for: note))
    }

    /// Produces the whole answer up front. Line-oriented capabilities join their items with
    /// newlines; `AIRepository` splits them back out.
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

        case .ask:
            // Grounded question answering arrives in Phase 4 with `NoteQA`.
            return ""
        }
    }
}
