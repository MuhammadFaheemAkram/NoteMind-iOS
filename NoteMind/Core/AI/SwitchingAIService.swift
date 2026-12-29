//
//  SwitchingAIService.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// Asks the engine that the user chose, and the one on the device when there is no other way.
struct SwitchingAIService: AIService {

    let onDevice: any AIService
    let server: any AIService

    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream {
        guard options.engine == .server else {
            return onDevice.run(capability, on: note, options: options)
        }
        return AIStream { continuation in
            let task = Task {
                var hasText = false
                do {
                    for try await piece in server.run(capability, on: note, options: options) {
                        hasText = true
                        continuation.yield(piece)
                    }
                    continuation.finish()
                } catch {
                    // After the first words the device must not take over: that would mix two
                    // answers into one.
                    guard !hasText, let reason = (error as? ServerError)?.fallbackReason else {
                        continuation.finish(throwing: error)
                        return
                    }
                    let source = AnswerSource(engine: .onDevice, fallbackReason: reason)
                    do {
                        for try await piece in onDevice.run(capability, on: note, options: options) {
                            continuation.yield(AIPiece(text: piece.text, source: source))
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func findTasks(in note: Note, options: AIRunOptions) async throws -> FoundTasks {
        guard options.engine == .server else {
            return try await onDevice.findTasks(in: note, options: options)
        }
        do {
            return try await server.findTasks(in: note, options: options)
        } catch {
            guard let reason = (error as? ServerError)?.fallbackReason else { throw error }
            let found = try await onDevice.findTasks(in: note, options: options)
            return FoundTasks(
                tasks: found.tasks,
                source: found.source.map { _ in AnswerSource(engine: .onDevice, fallbackReason: reason) }
            )
        }
    }
}
