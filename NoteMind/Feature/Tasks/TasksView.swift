//
//  TasksView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Placeholder for the library-wide task screen. Extraction works today — tasks appear
/// on their source note — and Phase 5 collects them all here, grouped by note.
struct TasksView: View {
    var body: some View {
        EmptyStateView(
            title: "No tasks yet",
            message: "Open a note and tap Extract Tasks to pull out its action items. Phase 5 gathers them all here.",
            systemImage: "checklist"
        )
        .background(Theme.Palette.background)
        .navigationTitle(AppTab.tasks.title)
    }
}

#Preview {
    NavigationStack {
        TasksView()
    }
    .environment(AppEnvironment.preview())
}
