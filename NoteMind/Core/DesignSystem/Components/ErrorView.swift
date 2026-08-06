//
//  ErrorView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// The `.error` branch of every async screen state.
struct ErrorView: View {
    let message: String
    var suggestion: String?
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(Theme.Palette.destructive)
            Text(message)
                .font(Theme.Typography.sectionTitle)
                .multilineTextAlignment(.center)
            if let suggestion {
                Text(suggestion)
                    .font(Theme.Typography.snippet)
                    .foregroundStyle(Theme.Palette.secondaryText)
                    .multilineTextAlignment(.center)
            }
            if let retry {
                NMButton(title: "Try again", systemImage: "arrow.clockwise", style: .secondary, action: retry)
                    .padding(.top, Theme.Spacing.xs)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    ErrorView(
        message: "Something went wrong saving your data.",
        suggestion: "Try again in a moment.",
        retry: {}
    )
}
