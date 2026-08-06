//
//  TasksViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// One note's worth of action items. A UI-shaping type (conventions §3.4): the store knows
/// tasks and notes separately, and this is where they meet for display.
struct TaskGroup: Identifiable, Equatable {
    let note: Note
    let tasks: [GeneratedTask]

    var id: UUID { note.id }

    var completedCount: Int {
        tasks.filter(\.isDone).count
    }

    var progressDescription: String {
        "\(completedCount) of \(tasks.count) done"
    }
}

enum TasksState: Equatable {
    case loading
    case empty
    case loaded([TaskGroup])
    case error(String)
}

@MainActor
@Observable
final class TasksViewModel {

    private(set) var state: TasksState = .loading

    private let observeTasks: ObserveTasksUseCase
    private let observeNotes: ObserveNotesUseCase
    private let toggleTask: ToggleTaskUseCase
    private let deleteTask: DeleteTaskUseCase

    private var tasks: [GeneratedTask] = []
    private var notes: [Note] = []

    // The two streams arrive independently; grouping is meaningless until both have. Without
    // this the screen would flash "no tasks" before the notes land.
    private var hasTasks = false
    private var hasNotes = false

    init(
        observeTasks: ObserveTasksUseCase,
        observeNotes: ObserveNotesUseCase,
        toggleTask: ToggleTaskUseCase,
        deleteTask: DeleteTaskUseCase
    ) {
        self.observeTasks = observeTasks
        self.observeNotes = observeNotes
        self.toggleTask = toggleTask
        self.deleteTask = deleteTask
    }

    convenience init(environment: AppEnvironment) {
        self.init(
            observeTasks: environment.observeTasks,
            observeNotes: environment.observeNotes,
            toggleTask: environment.toggleTask,
            deleteTask: environment.deleteTask
        )
    }

    func start() async {
        let notesTask = Task { [weak self] in
            guard let self else { return }
            for await notes in self.observeNotes() {
                self.notes = notes
                self.hasNotes = true
                self.rebuild()
            }
        }
        defer { notesTask.cancel() }

        for await tasks in observeTasks(noteID: nil) {
            self.tasks = tasks
            hasTasks = true
            rebuild()
        }
    }

    func toggle(taskID: UUID) {
        do {
            try toggleTask(id: taskID)
        } catch {
            state = .error(Self.message(for: error))
        }
    }

    func delete(taskID: UUID) {
        do {
            try deleteTask(id: taskID)
        } catch {
            state = .error(Self.message(for: error))
        }
    }

    private func rebuild() {
        guard hasTasks, hasNotes else { return }

        let tasksByNote = Dictionary(grouping: tasks, by: \.noteID)

        // Walking `notes` rather than the grouping dictionary gives group order for free:
        // notes already arrive newest-updated first.
        let groups = notes.compactMap { note -> TaskGroup? in
            guard let tasks = tasksByNote[note.id], !tasks.isEmpty else { return nil }
            return TaskGroup(note: note, tasks: tasks)
        }

        state = groups.isEmpty ? .empty : .loaded(groups)
    }

    private static func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
