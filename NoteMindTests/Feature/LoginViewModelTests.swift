//
//  LoginViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
struct LoginViewModelTests {

    private func make(
        _ server: StubServer,
        account: AccountState = .loggedOut(lastUser: nil, hasEnded: false)
    ) throws -> (LoginViewModel, LoginStore) {
        let logins = try TestFactory.makeLoginStore(server, isLoggedIn: false)
        let accounts = ServerAccountRepository(api: try TestFactory.makeAPI(server, logins: logins), logins: logins)
        let viewModel = LoginViewModel(
            signUp: SignUpUseCase(repository: accounts), logIn: LogInUseCase(repository: accounts), account: account
        )
        return (viewModel, logins)
    }

    private func refusing(_ status: Int, _ code: String) -> StubServer {
        StubServer { _ in .json(Data("{\"code\": \"\(code)\"}".utf8), status: status) }
    }

    @Test("Mistakes show at their field, and nothing is sent")
    func validates() async throws {
        let server = refusing(500, "INTERNAL_ERROR")
        let (viewModel, _) = try make(server)
        viewModel.isSignUp = true
        viewModel.email = "not an address"
        viewModel.password = "short"
        await viewModel.submit()

        #expect(viewModel.nameError != nil)
        #expect(viewModel.emailError != nil)
        #expect(viewModel.passwordError != nil)
        #expect(server.requests.isEmpty)

        viewModel.password = "long enough"
        #expect(viewModel.passwordError == nil)
    }

    @Test("A login with an old, short password is the server's business")
    func shortPassword() async throws {
        let server = StubServer { _ in .json(TestFactory.sessionJSON(access: "a", refresh: "r")) }
        let (viewModel, logins) = try make(server)
        viewModel.email = " Sara.Ahmed@Example.com "
        viewModel.password = " old "
        await viewModel.submit()

        #expect(logins.state == .loggedIn(TestFactory.sara))
        let sent = try Contract.object(#require(server.requests.first).body)
        #expect(sent == ["email": "sara.ahmed@example.com", "password": " old "])
    }

    @Test("Errors have words that fit a login", arguments: [
        (401, "UNAUTHORIZED", "email or the password"),
        (409, "EMAIL_TAKEN", "already an account"),
        (422, "WRONG_INVITE_CODE", "invitation code"),
        (422, "VALIDATION_ERROR", "email address"),
        (429, "TOO_MANY_REQUESTS", "a moment")
    ])
    func errors(status: Int, code: String, words: String) async throws {
        let server = refusing(status, code)
        let (viewModel, logins) = try make(server)
        viewModel.email = "sara.ahmed@example.com"
        viewModel.password = "kitabein"
        await viewModel.submit()

        #expect(viewModel.errorMessage?.contains(words) == true)
        #expect(!viewModel.isWorking)
        #expect(server.requests.count == 1)
        #expect(logins.state == .loggedOut(lastUser: nil, hasEnded: false))
    }

    @Test("After an ended login the screen knows who it was")
    func ended() throws {
        let server = refusing(500, "")
        let (ended, _) = try make(server, account: .loggedOut(lastUser: TestFactory.sara, hasEnded: true))
        #expect(ended.endedUser == TestFactory.sara)
        #expect(ended.email == TestFactory.sara.email)

        let (loggedOut, _) = try make(server, account: .loggedOut(lastUser: TestFactory.sara, hasEnded: false))
        #expect(loggedOut.endedUser == nil)
        #expect(loggedOut.email == TestFactory.sara.email)
    }
}
