//
//  SettingsViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// What Settings can change beyond a simple preference.
@MainActor
@Observable
final class SettingsViewModel {

    struct Failure: Equatable {
        let title: String
        let message: String
    }

    private(set) var failure: Failure?
    private(set) var didClearHistory = false

    /// The server is being told, so "Ask all my notes" can't be tapped again.
    private(set) var isChangingAsk = false

    /// `nil` in a build without a server.
    var user: User? {
        if case .loggedIn(let user) = logins.state { return user }
        return nil
    }

    var hasServer: Bool { logins.state != .noServer }
    var engine: AIEngine { settings.aiEngine }
    var asksMyNotes: Bool { settings.askMyNotes }

    /// "On this device" promises that nothing is sent.
    var canChangeAsk: Bool { engine == .server && !isChangingAsk }

    private let logins: LoginStore
    private let settings: SettingsStore
    private let chooseEngine: ChooseEngineUseCase
    private let allowAskMyNotes: AllowAskMyNotesUseCase
    private let clearAIHistory: ClearAIHistoryUseCase
    private let logOutUser: LogOutUseCase

    init(environment: AppEnvironment) {
        logins = environment.loginStore
        settings = environment.settingsStore
        chooseEngine = environment.chooseEngine
        allowAskMyNotes = environment.allowAskMyNotes
        clearAIHistory = environment.clearAIHistory
        logOutUser = environment.logOut
    }

    func choose(_ engine: AIEngine) async {
        await changeAsk { try await self.chooseEngine(engine) }
    }

    func setAsksMyNotes(_ isOn: Bool) async {
        await changeAsk { try await self.allowAskMyNotes(isOn) }
    }

    private func changeAsk(_ change: () async throws -> Void) async {
        guard !isChangingAsk else { return }
        isChangingAsk = true
        defer { isChangingAsk = false }
        do {
            try await change()
        } catch {
            failure = Failure(title: "Not changed", message: error.localizedDescription)
        }
    }

    func clearHistory() {
        do {
            try clearAIHistory()
            didClearHistory = true
        } catch {
            failure = Failure(title: "Couldn't clear", message: error.localizedDescription)
        }
    }

    func logOut() async {
        await logOutUser()
    }

    func dismissFailure() {
        failure = nil
    }

    func dismissCleared() {
        didClearHistory = false
    }
}
