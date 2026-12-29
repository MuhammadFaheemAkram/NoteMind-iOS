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

    /// An answer that broke off. Its text stays readable, but it is not part of the
    /// conversation: the store has neither the question nor the answer.
    private(set) var failure: FailedAnswer?

    struct FailedAnswer: Equatable {
        let question: String
        let partialText: String
        let message: String
        /// The way out when the real AI fails: a simpler answer, now.
        let canAnswerOnDevice: Bool
    }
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

    /// Who will be asked next, so the screen can say where the text goes.
    var chosenEngine: AIEngine { askNote.chosenEngine }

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

        if failure != nil {
            // The question that failed was never stored, so the transcript forgets it too.
            messages.removeLast()
        }
        messages.append(
            ChatMessage(noteID: noteID, role: .user, text: question, createdAt: clock.now)
        )
        stream(question, about: note, engine: nil)
    }

    func retry() {
        askAgain(engine: nil)
    }

    func answerOnDevice() {
        askAgain(engine: .onDevice)
    }

    /// The question is still the last message, so it isn't added a second time.
    private func askAgain(engine: AIEngine?) {
        guard !isStreaming, let note, let failure else { return }
        stream(failure.question, about: note, engine: engine)
    }

    private func stream(_ question: String, about note: Note, engine: AIEngine?) {
        failure = nil
        isStreaming = true
        streamingText = ""

        streamTask = Task { [weak self] in
            guard let self else { return }

            var source = AnswerSource.onDevice
            var brokenBy: (any Error)?
            do {
                for try await piece in self.askNote(note: note, question: question, engine: engine) {
                    self.streamingText += piece.text
                    source = piece.source
                }
            } catch {
                brokenBy = error
            }

            // Reached by the answer completing, by `stop()` cancelling this task, or by an
            // error. Cancellation is cooperative, so after a Stop whatever arrived is what gets
            // committed. The draft is cleared and the turn appended in one step, so the bubble
            // never flickers between the two.
            let answer = self.streamingText
            self.streamingText = ""
            self.isStreaming = false
            self.streamTask = nil

            if let brokenBy, !Task.isCancelled {
                self.failure = FailedAnswer(
                    question: question,
                    partialText: answer,
                    message: Self.message(for: brokenBy),
                    canAnswerOnDevice: brokenBy is ServerError
                )
            } else if !answer.isBlank {
                self.messages.append(
                    ChatMessage(
                        noteID: self.noteID,
                        role: .assistant,
                        text: answer,
                        createdAt: self.clock.now,
                        source: source
                    )
                )
            }
        }
    }

    /// Stops an answer mid-flight. Cancelling the task terminates the stream, which
    /// cancels the engine's producing task or closes the connection to the server — the work
    /// actually stops, it isn't just hidden.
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
            failure = nil
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    /// Whether an assistant turn quotes the note or is the engine speaking for itself.
    func isGrounded(_ message: ChatMessage) -> Bool {
        message.role == .assistant ? !NoteQA.isFallback(message.text) : true
    }

    /// The line under an answer that says where it came from. The engine's own fallback
    /// messages get none, because they must not claim to quote anything.
    func attribution(of message: ChatMessage) -> String? {
        guard message.role == .assistant else { return nil }
        if let notice = message.source.fallbackNotice { return notice }
        switch message.source.engine {
        case .server: return "Answered by the real AI"
        case .onDevice: return isGrounded(message) ? "Grounded in this note · on-device" : nil
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private static func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
