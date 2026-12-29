//
//  SettingsView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(Router.self) private var router

    @State private var isConfirmingClear = false
    @State private var isConfirmingLogOut = false
    @State private var errorMessage: String?
    @State private var didClear = false

    var body: some View {
        @Bindable var settings = environment.settingsStore

        Form {
            if environment.isUsingEphemeralStore {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text("Notes aren't being saved")
                                .font(Theme.Typography.sectionTitle)
                            Text("The database couldn't be opened, so NoteMind is running on temporary storage. Anything you write will be lost when the app closes.")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(Theme.Palette.secondaryText)
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.Palette.destructive)
                    }
                }
            }

            if case .loggedIn(let user) = environment.loginStore.state {
                Section {
                    LabeledContent(user.name, value: user.email)
                    Button("Log out") { isConfirmingLogOut = true }
                } header: {
                    Text("Account")
                } footer: {
                    Text("Your notes are only on this device, and stay here when you log out.")
                }
            }

            Section("Appearance") {
                Picker(selection: $settings.appearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Label(appearance.title, systemImage: appearance.symbolName)
                            .tag(appearance)
                    }
                } label: {
                    Text("Theme")
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section {
                NavigationLink(value: Route.tagManager) {
                    Label("Tags", systemImage: "tag")
                }
            } header: {
                Text("Library")
            } footer: {
                Text("Rename, recolour or remove the tags you've created.")
            }

            if hasServer {
                Section {
                    Picker("Who answers", selection: $settings.aiEngine) {
                        ForEach(AIEngine.allCases) { engine in
                            Text(engine.title).tag(engine)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Who answers")
                } footer: {
                    Text("On this device: simple answers, and nothing is sent. Real AI: when you use the assistant, the text of that note and your question go to your NoteMind server, and from there to Google Gemini. On its free plan, Google may use them to improve its products, so don't use private notes. When the server can't be reached, this device answers.")
                }
            }

            Section {
                Picker("Summary length", selection: $settings.summaryLength) {
                    ForEach(SummaryLength.allCases) { length in
                        Text("\(length.title) · up to \(length.maxPoints)").tag(length)
                    }
                }

                Picker("Typing speed", selection: $settings.streamingSpeed) {
                    ForEach(StreamingSpeed.allCases) { speed in
                        Text(speed.title).tag(speed)
                    }
                }
            } header: {
                Text("Assistant")
            } footer: {
                Text("Summary length caps how many key points Summarize returns. Typing speed is only for answers from this device: they are ready at once, so this is presentation, not progress. The real AI has its own pace.")
            }

            Section {
                Button(role: .destructive) {
                    isConfirmingClear = true
                } label: {
                    Label("Clear AI history", systemImage: "trash")
                }
            } footer: {
                Text("Removes every summary, extracted task and conversation. Your notes are untouched.")
            }

            Section {
                LabeledContent("Engine", value: settings.aiEngine.title)
                Text("The engine on this device uses rule-based text analysis and Apple's Natural Language framework. It's not a language model: it selects sentences your notes already contain rather than writing new ones, and uploads nothing. The real AI is a language model behind the NoteMind server. No AI keys ship with the app.")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Palette.secondaryText)
            } header: {
                Text("About the assistant")
            }

            Section("About") {
                LabeledContent("Version", value: Bundle.main.shortVersionString)
                LabeledContent("Build", value: Bundle.main.buildNumber)
            }
        }
        .navigationTitle(AppTab.settings.title)
        .confirmationDialog(
            "Clear AI history?",
            isPresented: $isConfirmingClear,
            titleVisibility: .visible
        ) {
            Button("Clear", role: .destructive) { clearAIHistory() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Summaries, extracted tasks and conversations are all removed. This can't be undone.")
        }
        .confirmationDialog("Log out?", isPresented: $isConfirmingLogOut, titleVisibility: .visible) {
            Button("Log out", role: .destructive) {
                Task { await environment.logOut() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Couldn't clear",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("AI history cleared", isPresented: $didClear) {
            Button("OK", role: .cancel) {}
        }
    }

    private var hasServer: Bool {
        environment.loginStore.state != .noServer
    }

    private func clearAIHistory() {
        do {
            try environment.clearAIHistory()
            didClear = true
        } catch {
            errorMessage = (error as? AppError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private extension Bundle {
    var shortVersionString: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    var buildNumber: String {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }
}

#Preview {
    let environment = AppEnvironment.preview()
    return NavigationStack {
        SettingsView()
    }
    .environment(environment)
    .environment(Router())
}
