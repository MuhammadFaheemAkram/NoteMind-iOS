//
//  PlaceholderScreen.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Scaffolding for screens whose real implementation lands in a later phase.
/// Every use of this is removed by Phase 5.
struct PlaceholderScreen: View {
    let title: String
    let message: String
    var systemImage: String = "hammer"

    var body: some View {
        EmptyStateView(title: title, message: message, systemImage: systemImage)
            .background(Theme.Palette.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        PlaceholderScreen(title: "Note", message: "Coming in Phase 2.", systemImage: "doc.text")
    }
}
