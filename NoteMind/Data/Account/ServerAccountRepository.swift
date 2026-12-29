//
//  ServerAccountRepository.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
final class ServerAccountRepository: AccountRepository {

    private let api: NoteMindAPI
    private let logins: LoginStore
    private let device: SwiftDataNoteRepository
    private let settings: SettingsStore
    private let account: AccountNotes

    init(api: NoteMindAPI, logins: LoginStore, device: SwiftDataNoteRepository, settings: SettingsStore) {
        self.api = api
        self.logins = logins
        self.device = device
        self.settings = settings
        self.account = AccountNotes(api: api)
    }

    func ownerOfNotes(besides email: String) -> User? {
        guard let owner = logins.state.user, owner.email != email else { return nil }
        // When the store can't be read, asking is the safe side.
        return (try? device.isEmpty()) == true ? nil : owner
    }

    func signUp(name: String, email: String, password: String, inviteCode: String?) async throws {
        try await start(
            "api/v1/auth/register",
            body: SignUpDTO(name: name, email: email, password: password, inviteCode: inviteCode),
            withoutNotes: "Your account is made, but your notes could not be loaded. Log in now."
        )
    }

    func logIn(email: String, password: String) async throws {
        try await start(
            "api/v1/auth/login",
            body: LogInDTO(email: email, password: password),
            withoutNotes: "Your notes could not be loaded, so you are not logged in yet."
        )
    }

    func logOut() async {
        let login = try? logins.current()
        logins.logOut()
        guard let login else { return }
        // If this fails, the server forgets the tokens by itself after 30 days, and nobody
        // has them any more.
        _ = try? await api.sendWithoutLogin(
            "api/v1/auth/logout",
            body: RefreshTokenDTO(refreshToken: login.tokens.refresh)
        )
    }

    func deleteAccount(password: String) async throws {
        try await api.send(.post, "api/v1/me/delete", body: PasswordDTO(password: password))
        // The user is forgotten last. If the store fails before, the notes still have an owner,
        // and don't end up in the account of the next user.
        logins.logOut()
        try device.removeEverything()
        settings.forgetAIChoices()
        logins.forgetUser()
    }

    /// The login is saved last. So without the notes there is no login, and no empty app that
    /// looks as if the notes are lost.
    private func start(
        _ path: String,
        body: some Encodable & Sendable,
        withoutNotes: String
    ) async throws {
        let session = try await session(path, body: body)
        let login = session.login
        let owner = logins.state.user
        // The email says who it is, and not the id: a new account with the same email is still
        // the same person.
        let isSamePerson = owner == nil || owner?.email == login.user.email
        // The same email with a new id: the server has lost the account, and this device has the
        // only copy.
        let hasLostAccount = owner != nil && owner?.id != login.user.id

        let notes: [AccountNote]
        do {
            if isSamePerson {
                // One that is too long can't go there. It stays here, instead of blocking every
                // login.
                for note in try device.accountNotes(onlyUnsaved: !hasLostAccount) where !note.isTooLong {
                    try await account.save(note, as: login)
                }
            }
            notes = try await account.all(as: login)
        } catch let error as ServerError {
            throw error.withWords(withoutNotes)
        }

        // Nothing waits from here on, so nothing can come in between.
        if !isSamePerson {
            try device.removeEverything()
            settings.forgetAIChoices()
        }
        try device.replaceNotes(with: notes)
        settings.askMyNotes = session.user.askMyNotes
        try logins.save(login)
    }

    private func session(_ path: String, body: some Encodable & Sendable) async throws -> SessionDTO {
        do {
            return try await NoteMindAPI.session(from: api.sendWithoutLogin(path, body: body))
        } catch let error as ServerError {
            // The same codes mean something else here than for a request with a login.
            throw switch error.code {
            case ServerError.unauthorized:
                ServerError(message: "The email or the password is wrong.", code: error.code)
            case "VALIDATION_ERROR":
                ServerError(message: "The server doesn't accept this email address.", code: error.code)
            default:
                error
            }
        }
    }
}
