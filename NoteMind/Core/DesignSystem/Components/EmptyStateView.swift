//
//  EmptyStateView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// The `.empty` branch of every async screen state, with an optional call to action.
struct EmptyStateView: View {
    let title: String
    let message: String
    var systemImage: String = "tray"
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: systemImage)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.Palette.secondaryText)
            Text(title)
                .font(Theme.Typography.sectionTitle)
            Text(message)
                .font(Theme.Typography.snippet)
                .foregroundStyle(Theme.Palette.secondaryText)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                NMButton(title: actionTitle, style: .secondary, action: action)
                    .padding(.top, Theme.Spacing.xs)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    EmptyStateView(
        title: "No notes yet",
        message: "Tap + to write your first note. NoteMind can summarize it for you afterwards.",
        systemImage: "note.text",
        actionTitle: "New note",
        action: {}
    )
}
