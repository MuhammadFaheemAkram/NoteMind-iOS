//
//  SummaryPanel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Shows the key points from the last Summarize run, or an invitation to run one.
struct SummaryPanel: View {
    let summary: NoteSummary?
    var isRunning: Bool = false
    let onRun: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Label("Summary", systemImage: "sparkles")
                    .font(Theme.Typography.sectionTitle)
                    .foregroundStyle(Theme.Palette.ai)
                Spacer()
                if let summary, !isRunning {
                    Button("Redo", action: onRun)
                        .font(Theme.Typography.caption)
                        .accessibilityLabel("Summarize again")
                        .accessibilityHint("Replaces the summary generated \(summary.generatedAt.relativeDescription())")
                }
            }

            if isRunning {
                HStack(spacing: Theme.Spacing.sm) {
                    ProgressView().controlSize(.small)
                    Text("Reading your note…")
                        .font(Theme.Typography.snippet)
                        .foregroundStyle(Theme.Palette.secondaryText)
                }
            } else if let summary {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    ForEach(Array(summary.points.enumerated()), id: \.offset) { _, point in
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                            Circle()
                                .fill(Theme.Palette.ai)
                                .frame(width: 5, height: 5)
                                .offset(y: -2)
                            Text(point)
                                .font(Theme.Typography.snippet)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                Text("Generated \(summary.generatedAt.relativeDescription()) \(summary.source.engine == .server ? "by the real AI" : "on this device")")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Palette.secondaryText)
            } else {
                Text("Pull out the key points without leaving the note.")
                    .font(Theme.Typography.snippet)
                    .foregroundStyle(Theme.Palette.secondaryText)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Theme.Palette.ai.opacity(0.08),
            in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        )
        .animation(Theme.Motion.standard, value: isRunning)
        .animation(Theme.Motion.standard, value: summary)
    }
}

#Preview {
    VStack(spacing: Theme.Spacing.lg) {
        SummaryPanel(summary: nil) {}
        SummaryPanel(summary: nil, isRunning: true) {}
        SummaryPanel(
            summary: NoteSummary(
                noteID: UUID(),
                points: [
                    "We agreed to ship the editor this week.",
                    "The team wants the summarizer to run entirely on device."
                ],
                generatedAt: Date().addingTimeInterval(-600)
            )
        ) {}
    }
    .padding()
    .background(Theme.Palette.background)
}
