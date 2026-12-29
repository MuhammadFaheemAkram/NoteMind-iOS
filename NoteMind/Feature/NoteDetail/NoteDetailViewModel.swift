//
//  NoteDetailViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

enum NoteDetailState: Equatable {
    case loading
    case loaded(Note)
    /// The note was deleted while this screen was open.
    case missing
    case error(String)
}

@MainActor
@Observable
final class NoteDetailViewModel {

    private(set) var state: NoteDetailState = .loading
    private(set) var summary: NoteSummary?
    private(set) var tasks: [GeneratedTask] = []

    /// Which assistant action is mid-flight. Drives the button spinners and blocks a
    /// second run against the same note.
    private(set) var runningAction: AIActionBar.Action?

    /// Surfaced as an alert; separate from `state` because an AI failure shouldn't
    /// replace a perfectly good note with an error screen.
    private(set) var aiFailure: AIFailure?

    var aiErrorMessage: String? { aiFailure?.message }

    struct AIFailure: Equatable {
        let message: String
        /// What can be tried again. `nil` when it wasn't a run that failed.
        var action: AIActionBar.Action?
        var canAnswerOnDevice = false
    }

    /// What the last run has to say besides its result: that the device answered instead of
    /// the real AI, or that there was nothing to find.
    private(set) var notice: String?

    private(set) var isDeleting = false
    private(set) var didDelete = false
    private(set) var deleteErrorMessage: String?

    let noteID: UUID

    private let observeNotes: ObserveNotesUseCase
    private let deleteNote: DeleteNoteUseCase
    private let observeSummary: ObserveSummaryUseCase
    private let observeTasks: ObserveTasksUseCase
    private let summarizeNote: SummarizeNoteUseCase
    private let extractTasks: ExtractTasksUseCase
    private let toggleTask: ToggleTaskUseCase

    private var aiTask: Task<Void, Never>?
    /// Tells the current run from a stopped one that is still finishing.
    private var currentRun: UUID?

    init(
        noteID: UUID,
        observeNotes: ObserveNotesUseCase,
        deleteNote: DeleteNoteUseCase,
        observeSummary: ObserveSummaryUseCase,
        observeTasks: ObserveTasksUseCase,
        summarizeNote: SummarizeNoteUseCase,
        extractTasks: ExtractTasksUseCase,
        toggleTask: ToggleTaskUseCase
    ) {
        self.noteID = noteID
        self.observeNotes = observeNotes
        self.deleteNote = deleteNote
        self.observeSummary = observeSummary
        self.observeTasks = observeTasks
        self.summarizeNote = summarizeNote
        self.extractTasks = extractTasks
        self.toggleTask = toggleTask
    }

    convenience init(environment: AppEnvironment, noteID: UUID) {
        self.init(
            noteID: noteID,
            observeNotes: environment.observeNotes,
            deleteNote: environment.deleteNote,
            observeSummary: environment.observeSummary,
            observeTasks: environment.observeTasks,
            summarizeNote: environment.summarizeNote,
            extractTasks: environment.extractTasks,
            toggleTask: environment.toggleTask
        )
    }

    /// Consumes three streams for as long as the view is on screen. The note stream is the
    /// outer loop; the two AI streams run as children so cancelling this tears all three
    /// down together.
    func start() async {
        let summaryTask = Task { [weak self] in
            guard let self else { return }
            for await summary in self.observeSummary(noteID: self.noteID) {
                self.summary = summary
            }
        }
        let tasksTask = Task { [weak self] in
            guard let self else { return }
            for await tasks in self.observeTasks(noteID: self.noteID) {
                self.tasks = tasks
            }
        }
        defer {
            summaryTask.cancel()
            tasksTask.cancel()
        }

        for await notes in observeNotes() {
            if let note = notes.first(where: { $0.id == noteID }) {
                state = .loaded(note)
            } else {
                state = .missing
            }
        }
    }

    // MARK: - Assistant

    /// Ask is not handled here — it presents a sheet, and navigation belongs to the view.
    /// - Parameter engine: overrides the choice in Settings for this one run.
    func perform(_ action: AIActionBar.Action, engine: AIEngine? = nil) {
        guard action != .ask, runningAction == nil, case .loaded(let note) = state else { return }

        let run = UUID()
        currentRun = run
        runningAction = action
        notice = nil
        aiTask = Task { [weak self] in
            guard let self else { return }
            defer { if self.currentRun == run { self.runningAction = nil } }
            do {
                switch action {
                case .summarize:
                    let summary = try await self.summarizeNote(note: note, engine: engine)
                    self.notice = summary.source.fallbackNotice
                case .extractTasks:
                    let found = try await self.extractTasks(note: note, engine: engine)
                    self.notice = found.source.map(\.fallbackNotice) ?? "Nothing to do in this note."
                case .ask:
                    break // handled by the view as a sheet presentation
                }
            } catch is CancellationError {
                // Leaving the screen mid-run is not a failure worth reporting.
            } catch {
                // After an ended login the login screen is already there.
                let canRepeat = (error as? ServerError) != .loginEnded
                self.aiFailure = AIFailure(
                    message: Self.message(for: error),
                    action: canRepeat ? action : nil,
                    canAnswerOnDevice: canRepeat && error is ServerError
                )
            }
        }
    }

    /// Cancels an in-flight run. The stream terminates, which cancels the engine's work.
    func cancelRunningAction() {
        aiTask?.cancel()
        aiTask = nil
        currentRun = nil
        runningAction = nil
    }

    func toggle(taskID: UUID) {
        do {
            try toggleTask(id: taskID)
        } catch {
            aiFailure = AIFailure(message: Self.message(for: error))
        }
    }

    func dismissAIError() {
        aiFailure = nil
    }

    // MARK: - Note

    func delete() async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await deleteNote(id: noteID)
            didDelete = true
        } catch {
            deleteErrorMessage = Self.message(for: error)
        }
    }

    func dismissDeleteError() {
        deleteErrorMessage = nil
    }

    private static func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
