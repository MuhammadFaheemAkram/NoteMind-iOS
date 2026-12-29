//
//  TasksView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Every action item the assistant has extracted, grouped by the note it came from.
struct TasksView: View {
    @Environment(Router.self) private var router
    @State private var viewModel: TasksViewModel

    init(viewModel: TasksViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                LoadingView(message: "Loading tasks…")

            case .empty:
                EmptyStateView(
                    title: "No tasks yet",
                    message: "Open a note and tap Extract Tasks. Anything actionable shows up here, grouped by the note it came from.",
                    systemImage: "checklist"
                )

            case .loaded(let groups):
                list(groups)

            case .error(let message):
                ErrorView(message: message, suggestion: "Try again in a moment.")
            }
        }
        .background(Theme.Palette.background)
        .navigationTitle(AppTab.tasks.title)
        .task { await viewModel.start() }
    }

    private func list(_ groups: [TaskGroup]) -> some View {
        List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.tasks) { task in
                        TaskRow(task: task) {
                            viewModel.toggle(taskID: task.id)
                        }
                        .listRowBackground(Theme.Palette.surface)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                viewModel.delete(taskID: task.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    header(for: group)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .animation(Theme.Motion.standard, value: groups)
    }

    private func header(for group: TaskGroup) -> some View {
        Button {
            router.push(.noteDetail(noteID: group.note.id))
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                Text(group.note.displayTitle)
                    .font(Theme.Typography.chip)
                    .lineLimit(1)
                Spacer(minLength: Theme.Spacing.sm)
                Text(group.progressDescription)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Palette.secondaryText)
                Image(systemName: "chevron.right")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Palette.secondaryText)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(group.note.displayTitle), \(group.progressDescription)")
        .accessibilityHint("Opens the note")
    }
}

#Preview {
    let environment = AppEnvironment.preview(seeded: false)
    let note = try? environment.deviceNotes.createNote(
        title: "Sprint planning",
        body: """
        TODO: write the migration note for the schema change.
        - [ ] Ask design about the empty state copy
        Update the changelog before the release.
        """,
        tagIDs: []
    )
    if let note {
        Task { try? await environment.extractTasks(note: note) }
    }
    return NavigationStack {
        TasksView(viewModel: TasksViewModel(environment: environment))
    }
    .environment(environment)
    .environment(Router())
}
