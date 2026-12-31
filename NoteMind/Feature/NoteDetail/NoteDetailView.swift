//
//  NoteDetailView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Read view for a note, with the assistant panel beneath it.
struct NoteDetailView: View {
    @Environment(Router.self) private var router
    @Environment(AppEnvironment.self) private var environment
    @State private var viewModel: NoteDetailViewModel
    @State private var isConfirmingDelete = false

    init(viewModel: NoteDetailViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        @Bindable var router = router

        return Group {
            switch viewModel.state {
            case .loading:
                LoadingView()

            case .loaded(let note):
                content(note)

            case .missing:
                EmptyStateView(
                    title: "Note deleted",
                    message: "This note is no longer in your library.",
                    systemImage: "trash",
                    actionTitle: "Back to notes",
                    action: { router.pop() }
                )

            case .error(let message):
                ErrorView(message: message)
            }
        }
        .background(Theme.Palette.background)
        .navigationTitle("Note")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if case .loaded = viewModel.state {
                ToolbarItem(placement: .topBarTrailing) {
                    if viewModel.isDeleting {
                        ProgressView()
                            .accessibilityLabel("Deleting")
                    } else {
                        Menu {
                            Button {
                                router.push(.noteEditor(noteID: viewModel.noteID))
                            } label: {
                                Label("Edit", systemImage: "square.and.pencil")
                            }
                            Button(role: .destructive) {
                                isConfirmingDelete = true
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("Note actions")
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete this note?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await viewModel.delete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its summary and tasks go with it. This can't be undone.")
        }
        .alert(
            "The note is still here",
            isPresented: Binding(
                get: { viewModel.deleteErrorMessage != nil },
                set: { if !$0 { viewModel.dismissDeleteError() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.dismissDeleteError() }
        } message: {
            Text(viewModel.deleteErrorMessage ?? "")
        }
        .onChange(of: viewModel.didDelete) { _, didDelete in
            if didDelete { router.pop() }
        }
        .alert(
            "The assistant stopped",
            isPresented: Binding(
                get: { viewModel.aiErrorMessage != nil },
                set: { if !$0 { viewModel.dismissAIError() } }
            ),
            presenting: viewModel.aiFailure
        ) { failure in
            if let action = failure.action {
                Button("Try again") { viewModel.perform(action) }
                if failure.canAnswerOnDevice {
                    Button("Use this device") { viewModel.perform(action, engine: .onDevice) }
                }
            }
            Button("OK", role: .cancel) { viewModel.dismissAIError() }
        } message: { failure in
            Text(failure.message)
        }
        .sheet(item: $router.presentedSheet) { sheet in
            switch sheet {
            case .askNote(let noteID):
                AskNoteView(viewModel: AskNoteViewModel(environment: environment, noteID: noteID))
            }
        }
        .onChange(of: environment.loginStore.state) { _, state in
            // A sheet lies above the login screen, which would come up behind it.
            if case .loggedOut = state { router.presentedSheet = nil }
        }
        .task { await viewModel.start() }
        .onDisappear { viewModel.cancelRunningAction() }
    }

    // MARK: - Content

    private func content(_ note: Note) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                header(note)

                if note.body.isBlank {
                    Text("This note has no body yet.")
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Palette.secondaryText)
                } else {
                    // One text of a very long note is too tall for iOS, which then draws nothing.
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(note.body.pieces().enumerated()), id: \.offset) { _, piece in
                            Text(piece)
                                .font(Theme.Typography.body)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }

                if let transcript = note.transcript {
                    SpokenWords(transcript: transcript)
                }

                Divider()

                AIActionBar(
                    runningAction: viewModel.runningAction,
                    // Nothing to summarize, extract or ask about until there's a body.
                    disabledActions: note.body.isBlank ? [.summarize, .extractTasks, .ask] : [],
                    onStop: { viewModel.cancelRunningAction() }
                ) { action in
                    if action == .ask {
                        router.present(.askNote(noteID: viewModel.noteID))
                    } else {
                        viewModel.perform(action)
                    }
                }

                if let notice = viewModel.notice {
                    Label(notice, systemImage: "info.circle")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Palette.secondaryText)
                }

                SummaryPanel(
                    summary: viewModel.summary,
                    isRunning: viewModel.runningAction == .summarize
                ) {
                    viewModel.perform(.summarize)
                }

                tasksSection
            }
            .padding(Theme.Spacing.lg)
        }
    }

    private func header(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(note.displayTitle)
                .font(Theme.Typography.screenTitle)

            Text("Updated \(note.updatedAt.relativeDescription()) · \(note.createdAt.shortDateTime)")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Palette.secondaryText)

            if !note.tags.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(note.tags) { tag in
                            TagChip(name: tag.name, colorHex: tag.colorHex)
                        }
                    }
                    .padding(.vertical, Theme.Spacing.xxs)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    @ViewBuilder
    private var tasksSection: some View {
        let isExtracting = viewModel.runningAction == .extractTasks

        if isExtracting || !viewModel.tasks.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                Label("Action items", systemImage: "checklist")
                    .font(Theme.Typography.sectionTitle)
                    .foregroundStyle(Theme.Palette.ai)

                if isExtracting {
                    HStack(spacing: Theme.Spacing.sm) {
                        ProgressView().controlSize(.small)
                        Text("Looking for action items…")
                            .font(Theme.Typography.snippet)
                            .foregroundStyle(Theme.Palette.secondaryText)
                    }
                } else {
                    ForEach(viewModel.tasks) { task in
                        TaskRow(task: task) {
                            viewModel.toggle(taskID: task.id)
                        }
                    }
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Theme.Palette.surface,
                in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            )
            .animation(Theme.Motion.standard, value: viewModel.tasks)
        }
    }
}

#Preview {
    let environment = AppEnvironment.preview(seeded: false)
    let tag = try? environment.addTag(name: "Work", existingTagCount: 0)
    let note = try? environment.deviceNotes.createNote(
        title: "Sprint planning",
        body: """
        We agreed to ship the editor this week.
        TODO: write the migration note for the schema change.
        Need to ask design about the empty state copy.
        """,
        tagIDs: [tag?.id].compactMap { $0 }
    )
    return NavigationStack {
        NoteDetailView(viewModel: NoteDetailViewModel(environment: environment, noteID: note?.id ?? UUID()))
    }
    .environment(environment)
    .environment(Router())
}
