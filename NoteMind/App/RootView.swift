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
    @Environment(AppEnvironment.self) private var environment
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            NotesListView(viewModel: NotesListViewModel(environment: environment))
                .navigationDestination(for: Route.self) { route in
                    RouteDestination(route: route)
                }
        }
        .environment(router)
    }
}

private struct TasksTab: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            TasksView(viewModel: TasksViewModel(environment: environment))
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

/// The single place a `Route` becomes a screen. View models are built here because
/// this is the deepest point that still has access to the environment before the
/// destination view's `@State` is initialised.
private struct RouteDestination: View {
    @Environment(AppEnvironment.self) private var environment
    let route: Route

    var body: some View {
        switch route {
        case .noteDetail(let noteID):
            NoteDetailView(viewModel: NoteDetailViewModel(environment: environment, noteID: noteID))
        case .noteEditor(let noteID):
            NoteEditorView(viewModel: NoteEditorViewModel(environment: environment, noteID: noteID))
        case .tagManager:
            TagManagerView(viewModel: TagManagerViewModel(environment: environment))
        }
    }
}

#Preview {
    RootView()
        .environment(AppEnvironment.preview())
}
