//
//  RemoteAIService.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// The assistant behind the NoteMind server: a real language model. The key for it is only on
/// the server.
struct RemoteAIService: AIService {

    private static let maxNoteLength = 20_000
    private static let maxQuestionLength = 500

    let api: NoteMindAPI

    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream {
        AIStream { continuation in
            let task = Task {
                do {
                    let request = try Self.request(for: capability, note: note)
                    var hasText = false
                    for try await event in api.stream("api/v1/ai/stream", body: request) {
                        guard let delta = event.delta, !delta.isEmpty else { continue }
                        hasText = hasText || !delta.isBlank
                        continuation.yield(AIPiece(text: delta, source: .server))
                    }
                    try Task.checkCancellation()
                    // No tasks is a good answer. No summary is not.
                    if !hasText, capability != .extractTasks { throw ServerError.badAnswer }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func request(for capability: AICapability, note: Note) throws -> ToolRequestDTO {
        // The server counts Unicode code points. `count` can be smaller, and then it would
        // refuse what the app thought was fine.
        guard note.body.unicodeScalars.count <= maxNoteLength else { throw ServerError.textTooLong }
        switch capability {
        case .summarize(let maxPoints):
            return ToolRequestDTO(tool: "summary", content: note.body, maxPoints: maxPoints)
        case .extractTasks:
            return ToolRequestDTO(tool: "action_items", content: note.body)
        case .ask(let question):
            guard question.unicodeScalars.count <= maxQuestionLength else { throw ServerError.textTooLong }
            return ToolRequestDTO(tool: "ask", content: note.body, question: question)
        }
    }
}
