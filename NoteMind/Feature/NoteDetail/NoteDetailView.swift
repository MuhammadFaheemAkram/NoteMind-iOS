//
//  NoteDetailView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Read view for a note. The AI panel below the body is a placeholder until Phase 3
/// wires up Summarize and Extract Tasks.
struct NoteDetailView: View {
    @Environment(Router.self) private var router
    @State private var viewModel: NoteDetailViewModel
    @State private var isConfirmingDelete = false

    init(viewModel: NoteDetailViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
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
        .confirmationDialog(
            "Delete this note?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                viewModel.delete()
                router.pop()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
        .task { await viewModel.start() }
    }

    private func content(_ note: Note) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text(note.displayTitle)
                        .font(Theme.Typography.screenTitle)

                    Text("Updated \(note.updatedAt.relativeDescription()) · \(note.createdAt.shortDateTime)")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Palette.secondaryText)
                }

                if !note.tags.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: Theme.Spacing.sm) {
                            ForEach(note.tags) { tag in
                                TagChip(name: tag.name, colorHex: tag.colorHex)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                if note.body.isBlank {
                    Text("This note has no body yet.")
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Palette.secondaryText)
                } else {
                    Text(note.body)
                        .font(Theme.Typography.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                aiPanelPlaceholder
            }
            .padding(Theme.Spacing.lg)
        }
    }

    private var aiPanelPlaceholder: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Label("Assistant", systemImage: "sparkles")
                .font(Theme.Typography.sectionTitle)
                .foregroundStyle(Theme.Palette.ai)
            Text("Summarize, Extract Tasks and Ask arrive in Phases 3 and 4. They'll run entirely on this device.")
                .font(Theme.Typography.snippet)
                .foregroundStyle(Theme.Palette.secondaryText)
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Palette.ai.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
    }
}

#Preview {
    let environment = AppEnvironment.preview(seeded: false)
    let tag = try? environment.addTag(name: "Work", existingTagCount: 0)
    let note = try? environment.createNote(
        title: "Sprint planning",
        body: """
        We agreed to ship the editor this week.
        TODO: write the migration note for the schema change.
        """,
        tagIDs: [tag?.id].compactMap { $0 }
    )
    return NavigationStack {
        NoteDetailView(viewModel: NoteDetailViewModel(environment: environment, noteID: note?.id ?? UUID()))
    }
    .environment(environment)
    .environment(Router())
}
