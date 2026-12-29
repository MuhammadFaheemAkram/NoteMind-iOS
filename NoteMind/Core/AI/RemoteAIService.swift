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

    /// The real AI has its own request for this, with dates and quotes.
    func findTasks(in note: Note, options: AIRunOptions) async throws -> FoundTasks {
        guard note.body.unicodeScalars.count <= Self.maxNoteLength else { throw ServerError.textTooLong }
        let request = TasksRequestDTO(content: note.body, writtenOn: Self.day(of: note.createdAt))
        let data = try await api.send(.post, "api/v1/ai/tasks", body: request, timeLimit: 60)
        guard let answer = try? ServerJSON.decode(TasksDTO.self, from: data) else { throw ServerError.badAnswer }
        return FoundTasks(
            tasks: answer.tasks.map {
                FoundTask(text: $0.title, quote: $0.quote, dueText: $0.dueText, dueDay: $0.dueDate)
            },
            source: answer.tasks.isEmpty ? nil : .server
        )
    }

    /// The day on this device, because "tomorrow" in a note counts from the day it was written.
    static func day(of date: Date, in timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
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
