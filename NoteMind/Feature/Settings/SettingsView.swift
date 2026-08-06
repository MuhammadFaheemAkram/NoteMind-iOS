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
                Text("Summary length caps how many key points Summarize returns. Typing speed only affects how fast an answer appears — the engine already has it, so this is presentation, not progress.")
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
                LabeledContent("Engine", value: "On-device")
                Text("NoteMind's assistant runs entirely on this device using rule-based text analysis and Apple's Natural Language framework. It's not a language model: it selects sentences your notes already contain rather than writing new ones. Nothing is uploaded and no API keys ship with the app.")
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
