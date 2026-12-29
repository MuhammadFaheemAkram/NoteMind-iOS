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
/// transport. The real AI ignores `chunkDelay`, because its pacing comes from the network.
struct AIRunOptions: Sendable, Equatable {
    /// Pause between emitted chunks. `.zero` for results the caller drains anyway.
    var chunkDelay: Duration = .zero

    /// What the user chose, resolved by the caller for the same reason as `maxPoints`.
    var engine: AIEngine = .onDevice
}

/// The next piece of an answer, and who wrote it.
struct AIPiece: Sendable, Equatable {
    let text: String
    let source: AnswerSource
}

/// An answer on its way. It ends normally only when the answer is complete; everything else
/// throws, so half an answer can't be mistaken for a whole one.
///
/// One exception, and it is Swift's: when the *consuming* task is cancelled, the loop just
/// ends. So whoever keeps a result checks for cancellation first.
typealias AIStream = AsyncThrowingStream<AIPiece, any Error>

/// The assistant, as the rest of the app sees it.
///
/// Everything is delivered as a stream so the UI can render output as it arrives and stop it
/// mid-flight. `FakeAIService` answers on the device, `RemoteAIService` asks the server, and
/// `SwitchingAIService` picks one of them.
///
/// Cancelling the consuming task ends the stream and stops the work behind it.
protocol AIService: Sendable {
    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream
}

extension AIService {
    /// Convenience for callers that drain the stream and don't care about pacing.
    func run(_ capability: AICapability, on note: Note) -> AIStream {
        run(capability, on: note, options: AIRunOptions())
    }
}
