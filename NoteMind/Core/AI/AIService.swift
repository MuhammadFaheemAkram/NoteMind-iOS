//
//  AIService.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// What the assistant can be asked to do.
///
/// `summarize` carries its own point budget rather than reading a setting, which is what
/// keeps `AIService` stateless and therefore `Sendable` — the caller resolves the user's
/// preference and passes it in.
enum AICapability: Sendable, Equatable {
    case summarize(maxPoints: Int)
    case extractTasks
    case ask(question: String)
}

/// How the result is *delivered*, as opposed to what it contains.
///
/// The split is deliberate: capability parameters describe the answer, options describe the
/// transport. A networked implementation would honour cancellation the same way and simply
/// ignore `chunkDelay`, because a real model's pacing comes from the network.
struct AIRunOptions: Sendable, Equatable {
    /// Pause between emitted chunks. `.zero` for results the caller drains anyway.
    var chunkDelay: Duration = .zero

    init(chunkDelay: Duration = .zero) {
        self.chunkDelay = chunkDelay
    }
}

/// The assistant, as the rest of the app sees it.
///
/// Everything is delivered as an `AsyncStream<String>` so the UI can render output as it
/// arrives and stop it mid-flight. That shape is deliberate: it is what a real LLM
/// integration looks like, so swapping `FakeAIService` for a networked implementation is
/// a change of one line in `AppEnvironment` and nothing else.
///
/// Cancelling the consuming task ends the stream and stops the work behind it.
protocol AIService: Sendable {
    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AsyncStream<String>
}

extension AIService {
    /// Convenience for callers that drain the stream and don't care about pacing.
    func run(_ capability: AICapability, on note: Note) -> AsyncStream<String> {
        run(capability, on: note, options: AIRunOptions())
    }
}
