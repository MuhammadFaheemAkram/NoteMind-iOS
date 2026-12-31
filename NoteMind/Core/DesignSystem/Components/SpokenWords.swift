//
//  SpokenWords.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import SwiftUI

/// What was said, word for word, next to the note that the AI made from it.
struct SpokenWords: View {
    let transcript: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Label("What you said", systemImage: "quote.opening")
                .font(Theme.Typography.sectionTitle)
            Text(transcript)
                .font(Theme.Typography.snippet)
                .foregroundStyle(Theme.Palette.secondaryText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Urdu letters start on the right, also on a phone that is set to English.
                .environment(\.layoutDirection, transcript.startsRightToLeft ? .rightToLeft : .leftToRight)
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Theme.Palette.surface,
            in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        )
    }
}

#Preview {
    VStack {
        SpokenWords(transcript: "Okay, plan the next release.")
        SpokenWords(transcript: "نادیہ کے ساتھ meeting ہے")
    }
    .padding()
}
