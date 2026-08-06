//
//  SettingsView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Appearance is wired up in Phase 1 because the theme is part of the foundation.
/// Streaming speed, summary length and "clear AI history" join it in Phase 5.
struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settingsStore

        Form {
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

            Section("Assistant") {
                LabeledContent("Engine", value: "On-device")
                Text("NoteMind's assistant runs entirely on this device using rule-based text analysis and Apple's Natural Language framework. Nothing is uploaded and no API keys ship with the app.")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Palette.secondaryText)
            }

            Section("About") {
                LabeledContent("Version", value: Bundle.main.shortVersionString)
                LabeledContent("Build", value: Bundle.main.buildNumber)
            }
        }
        .navigationTitle(AppTab.settings.title)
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
    NavigationStack {
        SettingsView()
    }
    .environment(AppEnvironment.preview())
}
