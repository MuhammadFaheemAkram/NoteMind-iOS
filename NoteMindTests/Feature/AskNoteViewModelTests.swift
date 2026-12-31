//
//  AskNoteViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
@Suite(.serialized)
struct AskNoteViewModelTests {

    private let body = """
    We agreed to ship the editor this week, because the editor is what users asked for most.
    Marketing will publish a blog post about the release on Friday.
    Priya owns the migration note for the schema change.
    """

    private func makeStack(
        speed: StreamingSpeed = .instant
    ) throws -> (notes: SwiftDataNoteRepository, ai: SwiftDataAIRepository, settings: SettingsStore) {
        let (notes, ai) = try TestFactory.makeAIStack()
        let settings = SettingsStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        settings.streamingSpeed = speed
        return (notes, ai, settings)
    }

    private func makeViewModel(
        noteID: UUID,
        notes: SwiftDataNoteRepository,
        ai: SwiftDataAIRepository,
        settings: SettingsStore
    ) -> AskNoteViewModel {
        AskNoteViewModel(
            noteID: noteID,
            getNote: GetNoteUseCase(repository: notes),
            askNote: AskNoteUseCase(repository: ai, settings: settings),
            loadChatHistory: LoadChatHistoryUseCase(repository: ai),
            clearChat: ClearChatUseCase(repository: ai),
            clock: FixedClock()
        )
    }

    // MARK: - Loading

    @Test("Starting loads the note and an empty conversation")
    func startsEmpty() throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])

        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        #expect(viewModel.note == note)
        #expect(viewModel.messages.isEmpty)
        #expect(viewModel.isEmptyConversation)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("Starting restores a conversation persisted earlier")
    func restoresHistory() async throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        for try await _ in ai.ask(note: note, question: "When does the editor ship?", chunkDelay: .zero) {}

        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        #expect(viewModel.messages.count == 2)
        #expect(viewModel.messages.first?.role == .user)
        #expect(!viewModel.isEmptyConversation)
    }

    @Test("Opening a note that no longer exists reports an error")
    func missingNoteReportsError() throws {
        let (notes, ai, settings) = try makeStack()

        let viewModel = makeViewModel(noteID: UUID(), notes: notes, ai: ai, settings: settings)
        viewModel.start()

        #expect(viewModel.note == nil)
        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.canSend == false)
    }

    // MARK: - Asking

    @Test("Asking appends the question, streams the answer, then commits it")
    func asksAndStreams() async throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.input = "When does the editor ship?"
        viewModel.ask()

        // The question shows immediately; the answer arrives over time.
        #expect(viewModel.messages.count == 1)
        #expect(viewModel.messages[0].role == .user)
        #expect(viewModel.isStreaming)
        #expect(viewModel.input.isEmpty)

        await waitUntil { !viewModel.isStreaming }

        #expect(viewModel.messages.count == 2)
        #expect(viewModel.messages[1].role == .assistant)
        #expect(viewModel.messages[1].text.localizedStandardContains("editor"))
        // The draft is cleared in the same step the turn is appended, so no stale bubble.
        #expect(viewModel.streamingText.isEmpty)
    }

    @Test("The streamed answer matches what gets committed")
    func streamedTextBecomesTheMessage() async throws {
        let (notes, ai, settings) = try makeStack(speed: .fast)
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.ask("When does the editor ship?")
        await waitUntil(turns: 1_000_000) { !viewModel.streamingText.isEmpty }
        let partial = viewModel.streamingText

        // This answer types itself in real time, which can take more turns than usual.
        await waitUntil(turns: 1_000_000) { !viewModel.isStreaming }

        #expect(try #require(viewModel.messages.last).text.hasPrefix(partial))
        #expect(viewModel.messages.count == 2)
    }

    @Test("An example question can be asked without typing")
    func asksExampleQuestion() async throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.ask(try #require(viewModel.exampleQuestions.first))
        await waitUntil { !viewModel.isStreaming }

        #expect(viewModel.messages.count == 2)
    }

    @Test("A blank question is ignored")
    func ignoresBlankQuestion() throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.input = "   "
        #expect(viewModel.canSend == false)

        viewModel.ask()
        #expect(viewModel.messages.isEmpty)
        #expect(viewModel.isStreaming == false)
    }

    @Test("A second question is ignored while one is still streaming")
    func ignoresConcurrentQuestions() async throws {
        let (notes, ai, settings) = try makeStack(speed: .slow)
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.ask("When does the editor ship?")
        viewModel.ask("Who owns the migration note?")

        #expect(viewModel.messages.count == 1)
        #expect(viewModel.canSend == false)

        viewModel.stop()
        await waitUntil { !viewModel.isStreaming }
    }

    @Test("A question the note doesn't cover gets the not-found answer", .enabled(if: LanguageAssets.areInstalled))
    func unansweredQuestion() async throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.ask("What is the Kubernetes budget?")
        await waitUntil { !viewModel.isStreaming }

        #expect(viewModel.messages[1].text == NoteQA.notFoundMessage)
        // The fallback is the engine's own wording, so it must not claim to quote the note.
        #expect(viewModel.isGrounded(viewModel.messages[1]) == false)
    }

    @Test("A real answer is marked as grounded, and the question is never marked")
    func groundingAttribution() async throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.ask("Who owns the migration note?")
        await waitUntil { !viewModel.isStreaming }

        #expect(viewModel.isGrounded(viewModel.messages[1]))
        #expect(viewModel.isGrounded(viewModel.messages[0]))
    }

    // MARK: - Stop

    @Test("Stop ends streaming and keeps what had arrived")
    func stopEndsStreaming() async throws {
        let (notes, ai, settings) = try makeStack(speed: .slow)
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.ask("When does the editor ship?")
        await waitUntil(turns: 1_000_000) { !viewModel.streamingText.isEmpty }
        let partial = viewModel.streamingText

        viewModel.stop()
        await waitUntil { !viewModel.isStreaming }

        #expect(viewModel.isStreaming == false)
        #expect(viewModel.streamingText.isEmpty)
        #expect(viewModel.messages.count == 2)
        let answer = viewModel.messages[1].text
        #expect(answer.hasPrefix(partial))
        // Stopped short of the whole answer.
        #expect(answer.count < NoteQA().answer(to: "When does the editor ship?", in: body).count)
    }

    @Test("Stop with nothing in flight is a no-op")
    func stopWhenIdleIsSafe() throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()

        viewModel.stop()

        #expect(viewModel.isStreaming == false)
        #expect(viewModel.messages.isEmpty)
    }

    // MARK: - Clearing

    @Test("Clearing empties the transcript and the store")
    func clearsConversation() async throws {
        let (notes, ai, settings) = try makeStack()
        let note = try notes.createNote(title: "Sprint planning", body: body, tagIDs: [])
        let viewModel = makeViewModel(noteID: note.id, notes: notes, ai: ai, settings: settings)
        viewModel.start()
        viewModel.ask("When does the editor ship?")
        await waitUntil { !viewModel.isStreaming }

        viewModel.clearConversation()

        #expect(viewModel.messages.isEmpty)
        #expect(viewModel.isEmptyConversation)
        #expect(try ai.chatHistory(noteID: note.id).isEmpty)
    }
}
