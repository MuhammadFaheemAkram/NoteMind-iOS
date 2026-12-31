//
//  RootView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// The login screen or the app. A build without a server goes straight to the app.
struct RootView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        ZStack {
            if let appID {
                TabShell()
                    .id(appID)
                    .accessibilityHidden(needsLogin)
            }
            if needsLogin {
                LoginView(viewModel: LoginViewModel(environment: environment))
            }
        }
        .tint(Theme.Palette.accent)
        .preferredColorScheme(environment.settingsStore.appearance.colorScheme)
    }

    private var needsLogin: Bool {
        if case .loggedOut = environment.loginStore.state { return true }
        return false
    }

    /// Whose app is open, or `nil` when there is none behind the login screen.
    ///
    /// When the *server* ended the login, there can be an unsaved note on the screen. So the
    /// app stays alive under the login screen, and is there again when the same user is back.
    private var appID: String? {
        switch environment.loginStore.state {
        case .noServer: "no-server"
        case .loggedIn(let user): user.id
        case .loggedOut(let lastUser, hasEnded: true): lastUser?.id
        case .loggedOut: nil
        }
    }
}

/// Three tabs, each owning its own navigation stack.
private struct TabShell: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var selectedTab: AppTab = .notes

    var body: some View {
        TabView(selection: $selectedTab) {
            NotesTab(onOpenSettings: { selectedTab = .settings })
                .tabItem { Label(AppTab.notes.title, systemImage: AppTab.notes.symbolName) }
                .tag(AppTab.notes)

            TasksTab()
                .tabItem { Label(AppTab.tasks.title, systemImage: AppTab.tasks.symbolName) }
                .tag(AppTab.tasks)

            // Only the server can answer from all notes.
            if environment.loginStore.state != .noServer {
                AskTab(onOpenSettings: { selectedTab = .settings })
                    .tabItem { Label(AppTab.ask.title, systemImage: AppTab.ask.symbolName) }
                    .tag(AppTab.ask)
            }

            SettingsTab()
                .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.symbolName) }
                .tag(AppTab.settings)
        }
    }
}

// MARK: - Tab containers

/// Each tab owns a `Router`; giving every stack its own instance is what keeps
/// tab history independent.
private struct NotesTab: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var router = Router()
    let onOpenSettings: () -> Void

    var body: some View {
        NavigationStack(path: $router.path) {
            NotesListView(viewModel: NotesListViewModel(environment: environment))
                .navigationDestination(for: Route.self) { route in
                    RouteDestination(route: route, onOpenSettings: onOpenSettings)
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

private struct AskTab: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var router = Router()
    let onOpenSettings: () -> Void

    var body: some View {
        NavigationStack(path: $router.path) {
            AskMyNotesView(
                viewModel: AskMyNotesViewModel(environment: environment),
                onOpenSettings: onOpenSettings
            )
            .navigationDestination(for: Route.self) { route in
                RouteDestination(route: route)
            }
        }
        .environment(router)
    }
}

private struct SettingsTab: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            SettingsView(viewModel: SettingsViewModel(environment: environment))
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
    var onOpenSettings: () -> Void = {}

    var body: some View {
        switch route {
        case .noteDetail(let noteID):
            NoteDetailView(viewModel: NoteDetailViewModel(environment: environment, noteID: noteID))
        case .noteEditor(let noteID):
            NoteEditorView(viewModel: NoteEditorViewModel(environment: environment, noteID: noteID))
        case .tagManager:
            TagManagerView(viewModel: TagManagerViewModel(environment: environment))
        case .voiceNote:
            VoiceNoteView(
                viewModel: VoiceNoteViewModel(environment: environment),
                onOpenSettings: onOpenSettings
            )
        }
    }
}

#Preview {
    RootView()
        .environment(AppEnvironment.preview())
}
