//
//  SwiftDataAIRepository.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// Drives `AIService` and persists what it produces.
///
/// Same isolation trade-off as `SwiftDataNoteRepository` — `@MainActor` because it uses
/// `mainContext`. The expensive part is not here: `AIService.run` is `nonisolated`, so the
/// NaturalLanguage analysis happens off the main actor and only the finished text comes
/// back to be stored.
@MainActor
final class SwiftDataAIRepository: AIRepository {

    /// Retained so `mainContext` stays valid for the repository's lifetime.
    private let container: ModelContainer
    private let context: ModelContext
    private let service: any AIService
    private let clock: any AppClock
    private let broadcaster: StoreChangeBroadcaster

    private var summaryObservers: [UUID: (noteID: UUID, continuation: AsyncStream<NoteSummary?>.Continuation)] = [:]
    private var taskObservers: [UUID: (noteID: UUID?, continuation: AsyncStream<[GeneratedTask]>.Continuation)] = [:]

    private var broadcastToken: UUID?

    init(
        container: ModelContainer,
        service: any AIService,
        broadcaster: StoreChangeBroadcaster,
        clock: any AppClock = SystemClock()
    ) {
        self.container = container
        self.context = container.mainContext
        self.service = service
        self.broadcaster = broadcaster
        self.clock = clock

        // Notes and AI output are linked by cascade delete, so this repository has to
        // republish when *any* repository writes — not just when it writes itself.
        self.broadcastToken = broadcaster.subscribe { [weak self] in
            self?.publish()
        }
    }

    deinit {
        // `broadcaster` and `broadcastToken` are main-actor state; capture them into the
        // hop rather than touching `self` from a nonisolated `deinit`.
        if let token = broadcastToken {
            let broadcaster = broadcaster
            Task { @MainActor in broadcaster.unsubscribe(token) }
        }
    }

    // MARK: - Observation

    func observeSummary(noteID: UUID) -> AsyncStream<NoteSummary?> {
        AsyncStream { continuation in
            let token = UUID()
            summaryObservers[token] = (noteID, continuation)
            continuation.yield(try? summary(noteID: noteID))
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.summaryObservers[token] = nil
                }
            }
        }
    }

    func observeTasks(noteID: UUID?) -> AsyncStream<[GeneratedTask]> {
        AsyncStream { continuation in
            let token = UUID()
            taskObservers[token] = (noteID, continuation)
            continuation.yield((try? tasks(noteID: noteID)) ?? [])
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.taskObservers[token] = nil
                }
            }
        }
    }

    // MARK: - Running the assistant

    @discardableResult
    func summarize(note: Note, maxPoints: Int, engine: AIEngine) async throws -> NoteSummary {
        // Drained straight away, so pacing would be pure latency — no delay here.
        let answer = try await drain(
            service.run(.summarize(maxPoints: maxPoints), on: note, options: AIRunOptions(engine: engine))
        )
        let points = Self.lines(in: answer.text)
        let source = answer.source ?? .onDevice

        guard !points.isEmpty else {
            throw AppError.ai("Couldn't find anything to pull out of this note.")
        }

        guard let entity = try noteEntity(id: note.id) else { throw AppError.notFound }

        let generatedAt = clock.now
        if let existing = entity.summary {
            existing.points = points
            existing.generatedAt = generatedAt
            existing.engineRaw = source.engine.rawValue
        } else {
            let summary = NoteSummaryEntity(
                points: points,
                generatedAt: generatedAt,
                engineRaw: source.engine.rawValue
            )
            context.insert(summary)
            // Assign the relationship after insert — SwiftData wants both sides in the
            // context before they are linked.
            summary.note = entity
        }

        try save()
        broadcaster.storeDidChange()

        return NoteSummary(noteID: note.id, points: points, generatedAt: generatedAt, source: source)
    }

    @discardableResult
    func extractTasks(from note: Note, engine: AIEngine) async throws -> TaskExtraction {
        let answer = try await drain(
            service.run(.extractTasks, on: note, options: AIRunOptions(engine: engine))
        )
        let extracted = Self.lines(in: answer.text)

        guard let entity = try noteEntity(id: note.id) else { throw AppError.notFound }

        // Reconcile rather than replace, so re-running Extract Tasks doesn't wipe out
        // which items the user has already ticked off.
        let existingByText = Dictionary(
            entity.generatedTasks.map { ($0.text.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let extractedKeys = Set(extracted.map { $0.lowercased() })

        // The real AI finds other words for the same task on every run. Its ticked tasks stay,
        // because losing what the user did is worse than showing a task twice.
        for stale in entity.generatedTasks where !extractedKeys.contains(stale.text.lowercased()) {
            if engine == .server, stale.isDone { continue }
            context.delete(stale)
        }

        // Reassign positions on every run so the list always reads in note order, even
        // after an edit reorders the source text.
        let createdAt = clock.now
        for (index, line) in extracted.enumerated() {
            if let existing = existingByText[line.lowercased()] {
                existing.orderIndex = index
            } else {
                let task = GeneratedTaskEntity(text: line, orderIndex: index, createdAt: createdAt)
                context.insert(task)
                task.note = entity
            }
        }

        try save()
        broadcaster.storeDidChange()

        return TaskExtraction(tasks: try tasks(noteID: note.id), source: answer.source)
    }

    // MARK: - Editing

    func toggleTask(id: UUID) throws {
        guard let entity = try taskEntity(id: id) else { throw AppError.notFound }
        entity.isDone.toggle()
        try save()
        broadcaster.storeDidChange()
    }

    func deleteTask(id: UUID) throws {
        guard let entity = try taskEntity(id: id) else { throw AppError.notFound }
        context.delete(entity)
        try save()
        broadcaster.storeDidChange()
    }

    // MARK: - Ask

    func ask(note: Note, question: String, options: AIRunOptions) -> AIStream {
        AIStream { continuation in
            let task = Task { @MainActor in
                // Recorded before the first chunk so a stopped answer still leaves a
                // coherent conversation behind.
                let questionID = try? appendTurn(noteID: note.id, role: .user, text: question.trimmed)

                var answer = ""
                var source = AnswerSource.onDevice
                do {
                    for try await piece in service.run(.ask(question: question), on: note, options: options) {
                        answer += piece.text
                        source = piece.source
                        continuation.yield(piece)
                    }
                } catch where !Task.isCancelled {
                    // Broken, not stopped. Asking again records the question again.
                    if let questionID { try? deleteTurn(id: questionID) }
                    continuation.finish(throwing: error)
                    return
                } catch {
                    // A Stop, like below.
                }

                // Cancellation is cooperative: the loop above simply ends, and what was
                // streamed before the Stop is what gets recorded.
                if !answer.isBlank {
                    _ = try? appendTurn(
                        noteID: note.id, role: .assistant, text: answer, engine: source.engine
                    )
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func chatHistory(noteID: UUID) throws -> [ChatMessage] {
        guard let entity = try noteEntity(id: noteID) else { return [] }
        return entity.chatTurns
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
            .compactMap(ChatMessageMapper.toDomain)
    }

    func clearChat(noteID: UUID) throws {
        guard let entity = try noteEntity(id: noteID) else { throw AppError.notFound }
        for turn in entity.chatTurns {
            context.delete(turn)
        }
        try save()
        broadcaster.storeDidChange()
    }

    private func appendTurn(
        noteID: UUID,
        role: ChatMessage.Role,
        text: String,
        engine: AIEngine? = nil
    ) throws -> UUID? {
        guard !text.isBlank else { return nil }
        guard let entity = try noteEntity(id: noteID) else { throw AppError.notFound }

        let turn = ChatTurnEntity(
            roleRaw: role.rawValue,
            text: text,
            orderIndex: entity.chatTurns.count,
            createdAt: clock.now,
            engineRaw: engine?.rawValue
        )
        context.insert(turn)
        turn.note = entity

        try save()
        broadcaster.storeDidChange()
        return turn.id
    }

    private func deleteTurn(id: UUID) throws {
        let descriptor = FetchDescriptor<ChatTurnEntity>(predicate: #Predicate { $0.id == id })
        for turn in try fetch(descriptor) {
            context.delete(turn)
        }
        try save()
        broadcaster.storeDidChange()
    }

    func clearAIHistory() throws {
        for summary in try fetch(FetchDescriptor<NoteSummaryEntity>()) {
            context.delete(summary)
        }
        for task in try fetch(FetchDescriptor<GeneratedTaskEntity>()) {
            context.delete(task)
        }
        for turn in try fetch(FetchDescriptor<ChatTurnEntity>()) {
            context.delete(turn)
        }
        try save()
        broadcaster.storeDidChange()
    }

    // MARK: - Streaming

    /// Collects a whole stream into one string.
    ///
    /// Summarize and Extract Tasks are consumed as finished results, so their chunks are
    /// joined here. Ask consumes the identical stream chunk by chunk instead — same
    /// producer, different consumer.
    ///
    /// Cancelling ends the loop as if the answer were complete, so that is checked at the end.
    private func drain(_ stream: AIStream) async throws -> (text: String, source: AnswerSource?) {
        var text = ""
        var source: AnswerSource?
        for try await piece in stream {
            text += piece.text
            source = piece.source
        }
        try Task.checkCancellation()
        return (text, source)
    }

    /// The engine's line-oriented capabilities separate items with newlines.
    private static func lines(in text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { String($0).trimmed }
            .filter { !$0.isEmpty }
    }

    // MARK: - Fetching

    private func summary(noteID: UUID) throws -> NoteSummary? {
        guard let entity = try noteEntity(id: noteID)?.summary else { return nil }
        return SummaryMapper.toDomain(entity)
    }

    private func tasks(noteID: UUID?) throws -> [GeneratedTask] {
        let descriptor = FetchDescriptor<GeneratedTaskEntity>(
            sortBy: [
                SortDescriptor(\.orderIndex, order: .forward),
                SortDescriptor(\.createdAt, order: .forward)
            ]
        )
        return try fetch(descriptor)
            .compactMap(GeneratedTaskMapper.toDomain)
            .filter { noteID == nil || $0.noteID == noteID }
    }

    private func noteEntity(id: UUID) throws -> NoteEntity? {
        var descriptor = FetchDescriptor<NoteEntity>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    private func taskEntity(id: UUID) throws -> GeneratedTaskEntity? {
        var descriptor = FetchDescriptor<GeneratedTaskEntity>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    private func fetch<T>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        do {
            return try context.fetch(descriptor)
        } catch {
            throw AppError.persistence(error.localizedDescription)
        }
    }

    private func save() throws {
        do {
            try context.save()
        } catch {
            throw AppError.persistence(error.localizedDescription)
        }
    }

    /// Re-reads and republishes to every live consumer.
    private func publish() {
        for observer in summaryObservers.values {
            observer.continuation.yield(try? summary(noteID: observer.noteID))
        }
        for observer in taskObservers.values {
            observer.continuation.yield((try? tasks(noteID: observer.noteID)) ?? [])
        }
    }
}
