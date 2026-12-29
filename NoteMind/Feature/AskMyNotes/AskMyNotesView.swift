//
//  AskMyNotesView.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import SwiftUI

/// One question to all notes, with the notes that the answer comes from.
struct AskMyNotesView: View {
    @Environment(Router.self) private var router
    @State private var viewModel: AskMyNotesViewModel
    @FocusState private var isInputFocused: Bool

    private let onOpenSettings: () -> Void
    private let bottomID = "answers-bottom"

    init(viewModel: AskMyNotesViewModel, onOpenSettings: @escaping () -> Void) {
        _viewModel = State(wrappedValue: viewModel)
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        Group {
            if viewModel.isAllowed {
                VStack(spacing: 0) {
                    if viewModel.turns.isEmpty {
                        EmptyStateView(
                            title: "What do you want to know?",
                            message: "The answer comes from your notes, and shows which ones. A new note can be found after some seconds.",
                            systemImage: "text.magnifyingglass"
                        )
                    } else {
                        answers
                    }
                    Divider()
                    inputBar
                }
            } else {
                EmptyStateView(
                    title: "Ask all your notes at once",
                    message: "For this, Google's AI has to read all your notes. You can switch that on in Settings, and read there what is sent.",
                    systemImage: "text.magnifyingglass",
                    actionTitle: "Open Settings",
                    action: onOpenSettings
                )
            }
        }
        .background(Theme.Palette.background)
        .navigationTitle("Ask my notes")
        .toolbar {
            if !viewModel.turns.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Start again") { viewModel.startAgain() }
                }
            }
        }
        .alert(
            "Not rated",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: - Answers

    private var answers: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: Theme.Spacing.lg) {
                    ForEach(viewModel.turns) { turn in
                        self.turn(turn)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(bottomID)
                }
                .padding(Theme.Spacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.turns) { old, new in
                // A thumb must not move the text away under the finger.
                guard old.last?.answer.text != new.last?.answer.text || old.last?.state != new.last?.state
                else { return }
                proxy.scrollTo(bottomID, anchor: .bottom)
            }
        }
    }

    private func turn(_ turn: AskTurn) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            StreamingBubble(role: .user, text: turn.question)

            if turn.state == .answering, turn.answer.text.isEmpty {
                HStack(spacing: Theme.Spacing.sm) {
                    ProgressView().controlSize(.small)
                    hint("Reading your notes…")
                }
            } else if !turn.answer.text.isEmpty {
                StreamingBubble(
                    role: .assistant,
                    text: turn.answer.text,
                    isStreaming: turn.state == .answering
                )
            }

            switch turn.state {
            case .answering:
                EmptyView()
            case .done:
                sources(turn.answer.sources)
                if turn.answer.id != nil { thumbs(turn) }
            case .stopped:
                hint("Stopped.")
                retryButton(turn)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(Theme.Typography.snippet)
                    .foregroundStyle(Theme.Palette.destructive)
                retryButton(turn)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func retryButton(_ turn: AskTurn) -> some View {
        if turn.id == viewModel.turns.last?.id {
            NMButton(title: "Try again", systemImage: "arrow.clockwise", style: .secondary) {
                viewModel.retry()
            }
        }
    }

    @ViewBuilder
    private func sources(_ sources: [NoteSource]) -> some View {
        if sources.isEmpty {
            hint("This answer has no source in your notes.")
        }
        ForEach(sources) { source in
            Button {
                if let noteID = source.noteID { router.push(.noteDetail(noteID: noteID)) }
            } label: {
                HStack(spacing: Theme.Spacing.sm) {
                    Text("[\(source.number)] \(source.displayTitle)")
                        .font(Theme.Typography.snippet)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if source.noteID == nil {
                        hint("Not on this device yet")
                    } else {
                        Image(systemName: "chevron.right")
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Palette.secondaryText)
                    }
                }
                .padding(Theme.Spacing.md)
                .background(
                    Theme.Palette.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(source.noteID == nil)
            .accessibilityHint(source.noteID == nil ? "" : "Opens the note")
        }
    }

    private func thumbs(_ turn: AskTurn) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            thumb(turn, .up, "Good answer", "hand.thumbsup")
            thumb(turn, .down, "Bad answer", "hand.thumbsdown")
        }
    }

    private func thumb(_ turn: AskTurn, _ rating: Rating, _ label: String, _ symbol: String) -> some View {
        let isChosen = turn.rating == rating
        return Button {
            Task { await viewModel.rate(turn.id, rating) }
        } label: {
            Image(systemName: isChosen ? "\(symbol).fill" : symbol)
                .foregroundStyle(isChosen ? Theme.Palette.ai : Theme.Palette.secondaryText)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.caption)
            .foregroundStyle(Theme.Palette.secondaryText)
    }

    // MARK: - Input

    private var inputBar: some View {
        HStack(spacing: Theme.Spacing.sm) {
            TextField(viewModel.turns.isEmpty ? "Your question" : "Ask more", text: $viewModel.question, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .focused($isInputFocused)
                .submitLabel(.send)
                .onSubmit { viewModel.ask() }
                .padding(.vertical, Theme.Spacing.sm + 2)
                .padding(.horizontal, Theme.Spacing.md)
                .background(Theme.Palette.surface, in: Capsule())

            if viewModel.isAnswering {
                Button {
                    viewModel.stop()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.title)
                        .foregroundStyle(Theme.Palette.destructive)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop")
            } else {
                Button {
                    isInputFocused = false
                    viewModel.ask()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .foregroundStyle(viewModel.canAsk ? Theme.Palette.ai : Theme.Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canAsk)
                .accessibilityLabel("Ask")
            }
        }
        .padding(Theme.Spacing.lg)
        .background(Theme.Palette.background)
    }
}

#Preview {
    let environment = AppEnvironment.preview()
    environment.settingsStore.askMyNotes = true
    return NavigationStack {
        AskMyNotesView(viewModel: AskMyNotesViewModel(environment: environment)) {}
    }
    .environment(environment)
    .environment(Router())
}
