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

    init(api: NoteMindAPI, logins: LoginStore) {
        self.api = api
        self.logins = logins
    }

    func signUp(name: String, email: String, password: String, inviteCode: String?) async throws {
        try await start(
            "api/v1/auth/register",
            body: SignUpDTO(name: name, email: email, password: password, inviteCode: inviteCode)
        )
    }

    func logIn(email: String, password: String) async throws {
        try await start("api/v1/auth/login", body: LogInDTO(email: email, password: password))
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

    private func start(_ path: String, body: some Encodable & Sendable) async throws {
        do {
            try logins.save(NoteMindAPI.session(from: await api.sendWithoutLogin(path, body: body)))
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
