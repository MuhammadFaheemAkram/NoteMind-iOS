//
//  AskNoteViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

@MainActor
@Observable
final class AskNoteViewModel {

    /// The conversation as displayed. Loaded once from the store, then appended to as turns
    /// complete.
    ///
    /// Deliberately *not* an observed stream. The repository persists both turns, but the
    /// in-flight answer only exists in `streamingText` until it finishes — so if the
    /// transcript were reactive, the moment the draft cleared and the persisted turn
    /// arrived would be two separate updates and the bubble would visibly blink. Appending
    /// locally makes it one update. Nothing else in the app writes chat turns, so there is
    /// no second writer to miss.
    private(set) var messages: [ChatMessage] = []

    /// The answer currently arriving, chunk by chunk.
    private(set) var streamingText = ""
    private(set) var isStreaming = false
    private(set) var errorMessage: String?
    private(set) var note: Note?

    var input = ""

    let noteID: UUID

    let exampleQuestions = [
        "What are the key points?",
        "What do I need to do?",
        "What did we decide?"
    ]

    var canSend: Bool {
        !input.isBlank && !isStreaming && note != nil
    }

    var isEmptyConversation: Bool {
        messages.isEmpty && streamingText.isEmpty
    }

    private let getNote: GetNoteUseCase
    private let askNote: AskNoteUseCase
    private let loadChatHistory: LoadChatHistoryUseCase
    private let clearChat: ClearChatUseCase
    private let clock: any AppClock

    private var streamTask: Task<Void, Never>?

    init(
        noteID: UUID,
        getNote: GetNoteUseCase,
        askNote: AskNoteUseCase,
        loadChatHistory: LoadChatHistoryUseCase,
        clearChat: ClearChatUseCase,
        clock: any AppClock
    ) {
        self.noteID = noteID
        self.getNote = getNote
        self.askNote = askNote
        self.loadChatHistory = loadChatHistory
        self.clearChat = clearChat
        self.clock = clock
    }

    convenience init(environment: AppEnvironment, noteID: UUID) {
        self.init(
            noteID: noteID,
            getNote: environment.getNote,
            askNote: environment.askNote,
            loadChatHistory: environment.loadChatHistory,
            clearChat: environment.clearChat,
            clock: environment.clock
        )
    }

    func start() {
        do {
            note = try getNote(id: noteID)
            guard note != nil else {
                errorMessage = AppError.notFound.errorDescription
                return
            }
            messages = try loadChatHistory(noteID: noteID)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    // MARK: - Asking

    func ask() {
        let question = input.trimmed
        guard !question.isEmpty else { return }
        input = ""
        ask(question)
    }

    func ask(_ question: String) {
        guard !isStreaming, let note else { return }

        messages.append(
            ChatMessage(noteID: noteID, role: .user, text: question, createdAt: clock.now)
        )
        isStreaming = true
        streamingText = ""

        streamTask = Task { [weak self] in
            guard let self else { return }

            for await chunk in self.askNote(note: note, question: question) {
                self.streamingText += chunk
            }

            // Reached either by the answer completing or by `stop()` cancelling this task —
            // cancellation is cooperative, so whatever arrived is what gets committed. The
            // draft is cleared and the turn appended in one step, so the bubble never
            // flickers between the two.
            let answer = self.streamingText
            self.streamingText = ""
            self.isStreaming = false
            self.streamTask = nil

            if !answer.isBlank {
                self.messages.append(
                    ChatMessage(noteID: self.noteID, role: .assistant, text: answer, createdAt: self.clock.now)
                )
            }
        }
    }

    /// Stops an answer mid-flight. Cancelling the task terminates the `AsyncStream`, which
    /// cancels the engine's producing task — the work actually stops, it isn't just hidden.
    func stop() {
        streamTask?.cancel()
    }

    // MARK: - History

    func clearConversation() {
        stop()
        do {
            try clearChat(noteID: noteID)
            messages = []
            streamingText = ""
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    /// Whether an assistant turn quotes the note or is the engine speaking for itself.
    func isGrounded(_ message: ChatMessage) -> Bool {
        message.role == .assistant ? !NoteQA.isFallback(message.text) : true
    }

    func dismissError() {
        errorMessage = nil
    }

    private static func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
