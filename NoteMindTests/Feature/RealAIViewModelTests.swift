//
//  RealAIViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// What the screens do when the real AI fails, or when the device answers for it.
@MainActor
@Suite(.serialized)
struct RealAIViewModelTests {

    /// Fails until it is told otherwise, and remembers who was asked.
    private final class MoodyService: AIService, @unchecked Sendable {
        let answer = Locked(ScriptedAIService(pieces: ["Half"], error: ServerError.interrupted))
        let asked = Locked<[AIEngine]>([])

        func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream {
            asked.withLock { $0.append(options.engine) }
            return answer.withLock { $0 }.run(capability, on: note, options: options)
        }
    }

    private struct Stack {
        let service: MoodyService
        let ai: SwiftDataAIRepository
        let ask: AskNoteViewModel
        let detail: NoteDetailViewModel
        let noteID: UUID
    }

    private func makeStack() throws -> Stack {
        let service = MoodyService()
        let (notes, ai) = try TestFactory.makeAIStack(service: service)
        let note = try notes.createNote(title: "Call", body: "Ship the editor.", tagIDs: [])
        let settings = SettingsStore(defaults: TestFactory.defaults())
        settings.aiEngine = .server
        let ask = AskNoteViewModel(
            noteID: note.id,
            getNote: GetNoteUseCase(repository: notes),
            askNote: AskNoteUseCase(repository: ai, settings: settings),
            loadChatHistory: LoadChatHistoryUseCase(repository: ai),
            clearChat: ClearChatUseCase(repository: ai),
            clock: FixedClock()
        )
        ask.start()
        let detail = NoteDetailViewModel(
            noteID: note.id,
            observeNotes: ObserveNotesUseCase(repository: notes),
            deleteNote: DeleteNoteUseCase(repository: notes),
            observeSummary: ObserveSummaryUseCase(repository: ai),
            observeTasks: ObserveTasksUseCase(repository: ai),
            summarizeNote: SummarizeNoteUseCase(repository: ai, settings: settings),
            extractTasks: ExtractTasksUseCase(repository: ai, settings: settings),
            toggleTask: ToggleTaskUseCase(repository: ai)
        )
        return Stack(service: service, ai: ai, ask: ask, detail: detail, noteID: note.id)
    }

    // MARK: - Ask

    @Test("A broken answer is shown but not part of the conversation, and Try again repeats the question")
    func retry() async throws {
        let stack = try makeStack()
        let (ask, service) = (stack.ask, stack.service)
        ask.ask("When?")
        await waitUntil { !ask.isStreaming }

        #expect(ask.messages.map(\.text) == ["When?"])
        #expect(ask.failure?.partialText == "Half")
        #expect(ask.failure?.canAnswerOnDevice == true)
        #expect(try stack.ai.chatHistory(noteID: stack.noteID).isEmpty)

        service.answer.withLock { $0 = ScriptedAIService(pieces: ["Friday."]) }
        ask.retry()
        await waitUntil { !ask.isStreaming }

        #expect(ask.failure == nil)
        #expect(ask.messages.map(\.text) == ["When?", "Friday."])
        #expect(ask.attribution(of: ask.messages[1]) == "Answered by the real AI")
        #expect(try stack.ai.chatHistory(noteID: stack.noteID).map(\.text) == ["When?", "Friday."])
    }

    @Test("The device can answer instead")
    func answerOnDevice() async throws {
        let stack = try makeStack()
        stack.ask.ask("When?")
        await waitUntil { !stack.ask.isStreaming }
        stack.ask.answerOnDevice()
        await waitUntil { !stack.ask.isStreaming }

        #expect(stack.service.asked.withLock { $0 } == [.server, .onDevice])
    }

    @Test("A new question forgets the one that failed")
    func newQuestion() async throws {
        let stack = try makeStack()
        stack.ask.ask("When?")
        await waitUntil { !stack.ask.isStreaming }
        stack.service.answer.withLock { $0 = ScriptedAIService(pieces: ["Bilal."]) }
        stack.ask.ask("Who?")
        await waitUntil { !stack.ask.isStreaming }

        #expect(stack.ask.messages.map(\.text) == ["Who?", "Bilal."])
        #expect(stack.ask.failure == nil)
    }

    @Test("An answer from the device says why it isn't from the real AI")
    func fallbackCaption() async throws {
        let stack = try makeStack()
        let source = AnswerSource(engine: .onDevice, fallbackReason: .noConnection)
        stack.service.answer.withLock { $0 = ScriptedAIService(pieces: ["Friday."], source: source) }
        stack.ask.ask("When?")
        await waitUntil { !stack.ask.isStreaming }

        #expect(stack.ask.attribution(of: stack.ask.messages[1])?.contains("can't be reached") == true)
    }

    // MARK: - Note

    private func withStarted(_ viewModel: NoteDetailViewModel, _ body: () async throws -> Void) async throws {
        let task = Task { await viewModel.start() }
        await waitUntil { viewModel.state != .loading }
        try await body()
        task.cancel()
    }

    @Test("A failed run offers both ways out, and the notice says when the device answered")
    func failedRun() async throws {
        let stack = try makeStack()
        let detail = stack.detail
        try await withStarted(detail) {
            detail.perform(.summarize)
            await waitUntil { detail.runningAction == nil }
            #expect(detail.aiFailure?.action == .summarize)
            #expect(detail.aiFailure?.canAnswerOnDevice == true)
            #expect(detail.summary == nil)
            detail.dismissAIError()

            let source = AnswerSource(engine: .onDevice, fallbackReason: .noAI)
            stack.service.answer.withLock { $0 = ScriptedAIService(pieces: ["A point"], source: source) }
            detail.perform(.summarize)
            await waitUntil { detail.runningAction == nil && detail.summary != nil }
            #expect(detail.notice?.contains("not available") == true)
            #expect(detail.summary?.points == ["A point"])
        }
    }

    @Test("An ended login offers nothing to repeat, because the login screen is there")
    func endedLogin() async throws {
        let stack = try makeStack()
        stack.service.answer.withLock { $0 = ScriptedAIService(error: ServerError.loginEnded) }
        try await withStarted(stack.detail) {
            stack.detail.perform(.summarize)
            await waitUntil { stack.detail.aiFailure != nil }
            #expect(stack.detail.aiFailure?.action == nil)
            #expect(stack.detail.aiFailure?.canAnswerOnDevice == false)
        }
    }

    @Test("Nothing to do says so")
    func nothingToDo() async throws {
        let stack = try makeStack()
        stack.service.answer.withLock { $0 = ScriptedAIService() }
        try await withStarted(stack.detail) {
            stack.detail.perform(.extractTasks)
            await waitUntil { stack.detail.runningAction == nil }
            #expect(stack.detail.notice == "Nothing to do in this note.")
            #expect(stack.detail.aiFailure == nil)
        }
    }

    @Test("A stopped run doesn't switch off the one after it")
    func stopThenRun() async throws {
        let stack = try makeStack()
        let detail = stack.detail
        stack.service.answer.withLock { $0 = ScriptedAIService(neverEnds: true) }
        try await withStarted(detail) {
            detail.perform(.summarize)
            await settle()
            detail.cancelRunningAction()
            #expect(detail.runningAction == nil)
            detail.perform(.extractTasks)
            await settle()
            #expect(detail.runningAction == .extractTasks)
            #expect(detail.aiFailure == nil)
            detail.cancelRunningAction()
        }
    }
}
