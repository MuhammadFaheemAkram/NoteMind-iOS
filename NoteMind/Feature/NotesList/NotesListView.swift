//
//  NotesListView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// The Notes tab root: search, tag filter, the note list, and swipe-to-delete.
struct NotesListView: View {
    @Environment(Router.self) private var router
    @Environment(AppEnvironment.self) private var environment
    @State private var viewModel: NotesListViewModel

    init(viewModel: NotesListViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            switch viewModel.state {
            case .loading:
                LoadingView(message: "Loading notes…")

            case .empty:
                emptyState

            case .loaded(let notes):
                VStack(spacing: 0) {
                    if viewModel.isFiltering {
                        resultCount(notes.count)
                    }
                    list(notes)
                }

            case .error(let message):
                ErrorView(message: message, suggestion: "Try again in a moment.")
            }
        }
        .background(Theme.Palette.background)
        .navigationTitle(AppTab.notes.title)
        .toolbar {
            // Only the server can write down what somebody says.
            if environment.loginStore.state != .noServer {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        // Two quick taps must not open it twice: there is only one microphone.
                        if router.path.isEmpty { router.push(.voiceNote) }
                    } label: {
                        Image(systemName: "mic")
                    }
                    .accessibilityLabel("Record a voice note")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.push(.noteEditor(noteID: nil))
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New note")
            }
        }
        .alert(
            "The note is still here",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .task { await viewModel.start() }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: Theme.Spacing.md) {
            SearchField(text: $viewModel.query, placeholder: "Search notes")

            if !viewModel.tags.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(viewModel.tags) { tag in
                            Button {
                                viewModel.selectTag(tag.id)
                            } label: {
                                TagChip(
                                    name: tag.name,
                                    colorHex: tag.colorHex,
                                    isSelected: viewModel.selectedTagID == tag.id
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Theme.Spacing.lg)
            }
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.bottom, Theme.Spacing.md)
        .background(Theme.Palette.background)
    }

    private func resultCount(_ count: Int) -> some View {
        HStack {
            Text(count == 1 ? "1 note" : "\(count) notes")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Palette.secondaryText)
            Spacer()
            Button("Clear") { viewModel.clearFilters() }
                .font(Theme.Typography.caption)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.bottom, Theme.Spacing.sm)
    }

    // MARK: - States

    private var emptyState: some View {
        Group {
            if viewModel.isFiltering {
                EmptyStateView(
                    title: "No matches",
                    message: "No note matches those filters.",
                    systemImage: "magnifyingglass",
                    actionTitle: "Clear filters",
                    action: { viewModel.clearFilters() }
                )
            } else {
                EmptyStateView(
                    title: "No notes yet",
                    message: "Tap + to write your first note.",
                    systemImage: "note.text",
                    actionTitle: "New note",
                    action: { router.push(.noteEditor(noteID: nil)) }
                )
            }
        }
    }

    private func list(_ notes: [Note]) -> some View {
        List {
            ForEach(notes) { note in
                Button {
                    router.push(.noteDetail(noteID: note.id))
                } label: {
                    NoteCard(note: note)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(
                    top: Theme.Spacing.xs,
                    leading: Theme.Spacing.lg,
                    bottom: Theme.Spacing.xs,
                    trailing: Theme.Spacing.lg
                ))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .swipeActions(edge: .trailing) {
                    // Without the destructive role: with it, the row goes away at once, also when
                    // the server can't be reached and the note stays.
                    Button {
                        Task { await viewModel.delete(noteID: note.id) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(Theme.Palette.destructive)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .animation(Theme.Motion.standard, value: notes)
    }
}

#Preview {
    let environment = AppEnvironment.preview()
    return NavigationStack {
        NotesListView(viewModel: NotesListViewModel(environment: environment))
    }
    .environment(environment)
    .environment(Router())
}
