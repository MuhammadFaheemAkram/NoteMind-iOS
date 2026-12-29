//
//  AskNoteView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// A chat sheet scoped to one note. The answer types itself in, and Stop genuinely
/// cancels the work behind it.
struct AskNoteView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: AskNoteViewModel
    @FocusState private var isInputFocused: Bool

    /// Anchor the scroll view pins to so new text stays visible while it streams.
    private let bottomID = "transcript-bottom"

    init(viewModel: AskNoteViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                transcript
                Divider()
                inputBar
            }
            .background(Theme.Palette.background)
            .navigationTitle("Ask this note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        viewModel.clearConversation()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(viewModel.isEmptyConversation || viewModel.isStreaming)
                    .accessibilityLabel("Clear conversation")
                }
            }
            .alert(
                "Something went wrong",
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
        .onAppear { viewModel.start() }
        // Leaving the sheet must stop the work, not just hide it.
        .onDisappear { viewModel.stop() }
    }

    // MARK: - Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Theme.Spacing.md) {
                    if viewModel.isEmptyConversation {
                        emptyState
                    } else {
                        ForEach(viewModel.messages) { message in
                            StreamingBubble(
                                role: message.role,
                                text: message.text,
                                caption: viewModel.attribution(of: message)
                            )
                        }
                        if viewModel.isStreaming {
                            StreamingBubble(
                                role: .assistant,
                                text: viewModel.streamingText,
                                isStreaming: true
                            )
                        }
                        if let failure = viewModel.failure {
                            failedAnswer(failure)
                        }
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(bottomID)
                }
                .padding(Theme.Spacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.streamingText) { _, _ in
                proxy.scrollTo(bottomID, anchor: .bottom)
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                withAnimation(Theme.Motion.standard) {
                    proxy.scrollTo(bottomID, anchor: .bottom)
                }
            }
            .onChange(of: viewModel.failure) { _, _ in
                withAnimation(Theme.Motion.standard) {
                    proxy.scrollTo(bottomID, anchor: .bottom)
                }
            }
        }
    }

    private func failedAnswer(_ failure: AskNoteViewModel.FailedAnswer) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            if !failure.partialText.isBlank {
                StreamingBubble(
                    role: .assistant,
                    text: failure.partialText,
                    caption: "Not finished, and not saved"
                )
            }
            Label(failure.message, systemImage: "exclamationmark.triangle")
                .font(Theme.Typography.snippet)
                .foregroundStyle(Theme.Palette.destructive)
            // Two buttons next to each other don't fit in large text.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.sm) { failureActions(failure) }
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) { failureActions(failure) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func failureActions(_ failure: AskNoteViewModel.FailedAnswer) -> some View {
        NMButton(title: "Try again", systemImage: "arrow.clockwise", style: .secondary) {
            viewModel.retry()
        }
        if failure.canAnswerOnDevice {
            NMButton(title: "Answer on this device", style: .secondary) {
                viewModel.answerOnDevice()
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: Theme.Spacing.lg) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Theme.Palette.ai)

            VStack(spacing: Theme.Spacing.xs) {
                Text("Ask about this note")
                    .font(Theme.Typography.sectionTitle)
                Text(privacyNote)
                    .font(Theme.Typography.snippet)
                    .foregroundStyle(Theme.Palette.secondaryText)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: Theme.Spacing.sm) {
                ForEach(viewModel.exampleQuestions, id: \.self) { question in
                    Button {
                        viewModel.ask(question)
                    } label: {
                        Text(question)
                            .font(Theme.Typography.snippet)
                            .padding(.vertical, Theme.Spacing.sm)
                            .padding(.horizontal, Theme.Spacing.lg)
                            .frame(maxWidth: .infinity)
                            .background(Theme.Palette.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, Theme.Spacing.sm)
        }
        .padding(.vertical, Theme.Spacing.xxl)
    }

    private var privacyNote: String {
        switch viewModel.chosenEngine {
        case .onDevice:
            "Answers come from this note's text only, on this device. If it isn't in the note, the assistant will say so."
        case .server:
            "This note and your question go to your NoteMind server, and from there to Google Gemini. Answers come from this note only."
        }
    }

    // MARK: - Input

    private var inputBar: some View {
        HStack(spacing: Theme.Spacing.sm) {
            TextField("Ask a question", text: $viewModel.input, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .focused($isInputFocused)
                .submitLabel(.send)
                .onSubmit { viewModel.ask() }
                .padding(.vertical, Theme.Spacing.sm + 2)
                .padding(.horizontal, Theme.Spacing.md)
                .background(Theme.Palette.surface, in: Capsule())

            if viewModel.isStreaming {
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
                        .foregroundStyle(viewModel.canSend ? Theme.Palette.ai : Theme.Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canSend)
                .accessibilityLabel("Send")
            }
        }
        .padding(Theme.Spacing.lg)
        .background(Theme.Palette.background)
        .animation(Theme.Motion.standard, value: viewModel.isStreaming)
    }
}

#Preview {
    let environment = AppEnvironment.preview(seeded: false)
    let note = try? environment.deviceNotes.createNote(
        title: "Sprint planning",
        body: """
        We agreed to ship the editor this week, because the editor is what users asked for.
        TODO: write the migration note for the schema change.
        The summarizer should run entirely on device, so the editor stays offline.
        """,
        tagIDs: []
    )
    return Color.clear
        .sheet(isPresented: .constant(true)) {
            AskNoteView(viewModel: AskNoteViewModel(environment: environment, noteID: note?.id ?? UUID()))
        }
        .environment(environment)
}
