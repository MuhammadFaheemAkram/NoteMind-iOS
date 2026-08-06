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
    private(set) var aiErrorMessage: String?

    let noteID: UUID

    private let observeNotes: ObserveNotesUseCase
    private let deleteNote: DeleteNoteUseCase
    private let observeSummary: ObserveSummaryUseCase
    private let observeTasks: ObserveTasksUseCase
    private let summarizeNote: SummarizeNoteUseCase
    private let extractTasks: ExtractTasksUseCase
    private let toggleTask: ToggleTaskUseCase

    private var aiTask: Task<Void, Never>?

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
    func perform(_ action: AIActionBar.Action) {
        guard action != .ask, runningAction == nil, case .loaded(let note) = state else { return }

        runningAction = action
        aiTask = Task { [weak self] in
            guard let self else { return }
            defer { self.runningAction = nil }
            do {
                switch action {
                case .summarize:
                    try await self.summarizeNote(note: note)
                case .extractTasks:
                    try await self.extractTasks(note: note)
                case .ask:
                    break // handled by the view as a sheet presentation
                }
            } catch is CancellationError {
                // Leaving the screen mid-run is not a failure worth reporting.
            } catch {
                self.aiErrorMessage = Self.message(for: error)
            }
        }
    }

    /// Cancels an in-flight run. The stream terminates, which cancels the engine's work.
    func cancelRunningAction() {
        aiTask?.cancel()
        aiTask = nil
        runningAction = nil
    }

    func toggle(taskID: UUID) {
        do {
            try toggleTask(id: taskID)
        } catch {
            aiErrorMessage = Self.message(for: error)
        }
    }

    func dismissAIError() {
        aiErrorMessage = nil
    }

    // MARK: - Note

    func delete() {
        do {
            try deleteNote(id: noteID)
        } catch {
            state = .error(Self.message(for: error))
        }
    }

    private static func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
