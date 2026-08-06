//
//  NotesListView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Phase 1 placeholder for the notes list. Phase 2 replaces the body with the real
/// list, search and tag filter backed by `NotesListViewModel` + SwiftData.
struct NotesListView: View {
    @Environment(Router.self) private var router

    var body: some View {
        EmptyStateView(
            title: "No notes yet",
            message: "Notes, search and tags arrive in Phase 2. NoteMind will then summarize, extract tasks from, and answer questions about whatever you write here.",
            systemImage: "note.text",
            actionTitle: "New note",
            action: { router.push(.noteEditor(noteID: nil)) }
        )
        .background(Theme.Palette.background)
        .navigationTitle(AppTab.notes.title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.push(.noteEditor(noteID: nil))
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New note")
            }
        }
    }
}

#Preview {
    NavigationStack {
        NotesListView()
    }
    .environment(AppEnvironment.preview())
    .environment(Router())
}
