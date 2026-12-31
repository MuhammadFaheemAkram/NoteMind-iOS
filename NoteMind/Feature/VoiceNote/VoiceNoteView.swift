//
//  VoiceNoteView.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import SwiftUI

/// Record, let the real AI write the note, and check it before it is saved.
struct VoiceNoteView: View {
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var viewModel: VoiceNoteViewModel
    @State private var isConfirmingLeave = false
    @FocusState private var isTyping: Bool

    private let onOpenSettings: () -> Void

    init(viewModel: VoiceNoteViewModel, onOpenSettings: @escaping () -> Void) {
        _viewModel = State(wrappedValue: viewModel)
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.Palette.background)
            .navigationTitle("Voice Note")
            .navigationBarTitleDisplayMode(.inline)
            .disabled(viewModel.isSaving)
            // Without its own button, a swipe or another tab would throw the recording away.
            .navigationBarBackButtonHidden(viewModel.hasSomethingToLose)
            .toolbar(viewModel.hasSomethingToLose ? .hidden : .automatic, for: .tabBar)
            .toolbar { toolbar }
            .confirmationDialog(
                "Leave without saving?",
                isPresented: $isConfirmingLeave,
                titleVisibility: .visible
            ) {
                Button("Leave", role: .destructive) { router.pop() }
                Button("Stay", role: .cancel) {}
            } message: {
                Text("What you said will be gone.")
            }
            .alert(
                "Couldn't save",
                isPresented: Binding(
                    get: { viewModel.saveErrorMessage != nil },
                    set: { if !$0 { viewModel.dismissSaveError() } }
                )
            ) {
                Button("OK", role: .cancel) { viewModel.dismissSaveError() }
            } message: {
                Text(viewModel.saveErrorMessage ?? "")
            }
            .onChange(of: viewModel.didSave) { _, didSave in
                if didSave { router.pop() }
            }
            .onChange(of: scenePhase) { _, phase in
                // Not for `.inactive`: that is also a question of iOS on top of the app.
                if phase == .background { viewModel.appLeft() }
            }
            .onDisappear { viewModel.discard() }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if viewModel.hasSomethingToLose, !viewModel.isSaving {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { isConfirmingLeave = true }
            }
        }
        if case .review = viewModel.step {
            ToolbarItem(placement: .topBarTrailing) {
                if viewModel.isSaving {
                    ProgressView()
                        .accessibilityLabel("Saving")
                } else {
                    Button("Save") { Task { await viewModel.save() } }
                        .fontWeight(.semibold)
                        .disabled(!viewModel.canSave)
                }
            }
            ToolbarItem(placement: .keyboard) {
                HStack {
                    Spacer()
                    Button("Done") { isTyping = false }
                }
            }
        }
    }

    // MARK: - Steps

    @ViewBuilder
    private var content: some View {
        switch viewModel.step {
        case .ready(let message):
            if viewModel.needsRealAI {
                EmptyStateView(
                    title: "This needs the real AI",
                    message: "The engine on this device can't write down what you say. You can choose the real AI in Settings, and read there what is sent.",
                    systemImage: "waveform",
                    actionTitle: "Open Settings",
                    action: onOpenSettings
                )
            } else if viewModel.isMicrophoneRefused {
                EmptyStateView(
                    title: "NoteMind can't hear you",
                    message: "A voice note needs the microphone, and it is switched off for this app. You can switch it on in the iOS Settings, under Privacy & Security, Microphone. The app only listens while you record.",
                    systemImage: "mic.slash",
                    actionTitle: "Open iOS Settings",
                    action: {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                )
            } else {
                ready(message)
            }
        case .recording(let seconds):
            recording(seconds)
        case .recorded(let message):
            notWritten(message)
        case .writing:
            writing
        case .review(let transcript):
            review(transcript)
        }
    }

    private func ready(_ message: String?) -> some View {
        centered {
            Text("Say it, and the AI writes the note")
                .font(Theme.Typography.sectionTitle)
            Text("Up to three minutes, in Urdu, English or both. You see the note before it is saved.")
                .font(Theme.Typography.snippet)
                .foregroundStyle(Theme.Palette.secondaryText)
            if let message {
                Text(message)
                    .font(Theme.Typography.snippet)
                    .foregroundStyle(Theme.Palette.destructive)
            }
            NMButton(title: "Start recording", systemImage: "mic", style: .ai) {
                Task { await viewModel.record() }
            }
            Text("Real AI: the recording goes to your NoteMind server, and from there to Google Gemini. On its free plan, Google may use it to improve its products, so say nothing private. Your server doesn't keep it.")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Palette.secondaryText)
        }
    }

    private func recording(_ seconds: Int) -> some View {
        centered {
            Image(systemName: "mic.fill")
                .font(.system(size: 44))
                .foregroundStyle(Theme.Palette.destructive)
                .accessibilityHidden(true)
            Text("Recording")
                .font(Theme.Typography.sectionTitle)
            Text(Self.time(seconds))
                .font(.system(.largeTitle, design: .rounded).monospacedDigit())
            Text("\(Self.time(VoiceNoteViewModel.maxSeconds - seconds)) left")
                .font(Theme.Typography.snippet.monospacedDigit())
                .foregroundStyle(Theme.Palette.secondaryText)
            NMButton(title: "Stop and write the note", systemImage: "stop.fill", style: .ai) {
                viewModel.finishRecording()
            }
            Button("Throw away", role: .destructive) { viewModel.cancelRecording() }
        }
        // A dark screen would end the recording.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func notWritten(_ message: String) -> some View {
        centered {
            Text("Not written yet")
                .font(Theme.Typography.sectionTitle)
            Text(message)
                .font(Theme.Typography.snippet)
                .foregroundStyle(Theme.Palette.secondaryText)
            NMButton(title: "Write the note", systemImage: "sparkles", style: .ai) { viewModel.write() }
            NMButton(title: "Record again", systemImage: "mic", style: .secondary) {
                Task { await viewModel.record() }
            }
        }
    }

    private var writing: some View {
        centered {
            ProgressView()
            Text("Writing your note…")
                .font(Theme.Typography.sectionTitle)
            Text("This usually takes less than 10 seconds.")
                .font(Theme.Typography.snippet)
                .foregroundStyle(Theme.Palette.secondaryText)
        }
    }

    private func review(_ transcript: String) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                Text("Check names, numbers and dates before you save. The AI can hear them wrong.")
                    .font(Theme.Typography.snippet)
                    .foregroundStyle(Theme.Palette.secondaryText)

                TextField("Title", text: $viewModel.title, axis: .vertical)
                    .font(Theme.Typography.screenTitle)
                    .focused($isTyping)

                // It grows with the text, so the original words are right below the note.
                TextField("Note", text: $viewModel.body, axis: .vertical)
                    .font(Theme.Typography.body)
                    .focused($isTyping)
                    .padding(Theme.Spacing.md)
                    .background(
                        Theme.Palette.surface,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                    )

                SpokenWords(transcript: transcript)
            }
            .padding(Theme.Spacing.lg)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// It scrolls, because with large text it can be taller than the screen.
    private func centered(@ViewBuilder _ content: () -> some View) -> some View {
        let column = VStack(spacing: Theme.Spacing.lg, content: content)
            .multilineTextAlignment(.center)
            .padding(Theme.Spacing.xl)
            .frame(maxWidth: .infinity)
        return ViewThatFits(in: .vertical) {
            column
            ScrollView { column }
        }
    }

    static func time(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

#Preview {
    let environment = AppEnvironment.preview()
    return NavigationStack {
        VoiceNoteView(viewModel: VoiceNoteViewModel(environment: environment), onOpenSettings: {})
    }
    .environment(environment)
    .environment(Router())
}
