//
//  RootView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// The app shell: three tabs, each owning its own navigation stack.
struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var selectedTab: AppTab = .notes

    var body: some View {
        TabView(selection: $selectedTab) {
            NotesTab()
                .tabItem { Label(AppTab.notes.title, systemImage: AppTab.notes.symbolName) }
                .tag(AppTab.notes)

            TasksTab()
                .tabItem { Label(AppTab.tasks.title, systemImage: AppTab.tasks.symbolName) }
                .tag(AppTab.tasks)

            SettingsTab()
                .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.symbolName) }
                .tag(AppTab.settings)
        }
        .tint(Theme.Palette.accent)
        .preferredColorScheme(environment.settingsStore.appearance.colorScheme)
    }
}

// MARK: - Tab containers

/// Each tab owns a `Router`; giving every stack its own instance is what keeps
/// tab history independent.
private struct NotesTab: View {
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            NotesListView()
                .navigationDestination(for: Route.self) { route in
                    RouteDestination(route: route)
                }
        }
        .environment(router)
    }
}

private struct TasksTab: View {
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            TasksView()
                .navigationDestination(for: Route.self) { route in
                    RouteDestination(route: route)
                }
        }
        .environment(router)
    }
}

private struct SettingsTab: View {
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            SettingsView()
                .navigationDestination(for: Route.self) { route in
                    RouteDestination(route: route)
                }
        }
        .environment(router)
    }
}

// MARK: - Route resolution

/// The single place a `Route` becomes a screen. Phase 2 replaces these
/// placeholders with the real editor and detail views.
private struct RouteDestination: View {
    let route: Route

    var body: some View {
        switch route {
        case .noteDetail(let noteID):
            PlaceholderScreen(
                title: "Note",
                message: "The note detail screen arrives in Phase 2.\n\(noteID.uuidString)",
                systemImage: "doc.text"
            )
        case .noteEditor(let noteID):
            PlaceholderScreen(
                title: noteID == nil ? "New Note" : "Edit Note",
                message: "The note editor arrives in Phase 2.",
                systemImage: "square.and.pencil"
            )
        }
    }
}

#Preview {
    RootView()
        .environment(AppEnvironment.preview())
}
