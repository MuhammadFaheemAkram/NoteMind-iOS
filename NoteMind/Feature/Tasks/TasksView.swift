//
//  TasksView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Phase 1 placeholder for the generated-tasks screen. Phase 5 fills this in with
/// every AI-extracted task grouped by its source note.
struct TasksView: View {
    var body: some View {
        EmptyStateView(
            title: "No tasks yet",
            message: "Tasks that NoteMind extracts from your notes will collect here. The extractor arrives in Phase 3.",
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
