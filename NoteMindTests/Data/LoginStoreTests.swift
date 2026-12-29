//
//  LoginStoreTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
struct LoginStoreTests {

    private let server = ServerConfig(baseURL: URL(string: "https://example.com"))
    private let login = Login(user: TestFactory.sara, tokens: Tokens(access: "a", refresh: "r"))

    private func store(_ defaults: UserDefaults, _ vault: any TokenVault) -> LoginStore {
        LoginStore(server: server, defaults: defaults, vault: vault)
    }

    @Test("A build without a server has nothing to log in to")
    func noServer() {
        let store = LoginStore(server: .none, defaults: TestFactory.defaults(), vault: MemoryVault())
        #expect(store.state == .noServer)
    }

    @Test("A login survives a restart of the app")
    func survivesRestart() throws {
        let (defaults, vault) = (TestFactory.defaults(), MemoryVault())
        try store(defaults, vault).save(login)

        let reloaded = store(defaults, vault)
        #expect(reloaded.state == .loggedIn(TestFactory.sara))
        #expect(try reloaded.current() == login)
    }

    /// iOS deletes the defaults with the app, but not the Keychain.
    @Test("Tokens from an earlier installation are thrown away")
    func reinstall() throws {
        let vault = MemoryVault(login.tokens)
        #expect(store(TestFactory.defaults(), vault).state == .loggedOut(lastUser: nil, hasEnded: false))
        #expect(vault.read() == nil)
    }

    @Test("After a log out only the user is remembered")
    func logOut() throws {
        let (defaults, vault) = (TestFactory.defaults(), MemoryVault())
        let store = store(defaults, vault)
        try store.save(login)
        store.logOut()

        #expect(vault.read() == nil)
        #expect(try store.current() == nil)
        #expect(self.store(defaults, vault).state == .loggedOut(lastUser: TestFactory.sara, hasEnded: false))
    }

    @Test("A login that the server ended is still ended after a restart")
    func ended() throws {
        let (defaults, vault) = (TestFactory.defaults(), MemoryVault())
        let store = store(defaults, vault)
        try store.save(login)
        store.end(login)

        #expect(self.store(defaults, vault).state == .loggedOut(lastUser: TestFactory.sara, hasEnded: true))
    }

    @Test("A login from before the notes were in the account has to be done again")
    func loginWithoutNotes() throws {
        let (defaults, vault) = (TestFactory.defaults(), MemoryVault())
        try store(defaults, vault).save(login)
        defaults.removeObject(forKey: "account.hasFetchedNotes")

        #expect(store(defaults, vault).state == .loggedOut(lastUser: TestFactory.sara, hasEnded: true))
        #expect(vault.read() == nil)
    }

    @Test("A forgotten user is gone after a restart too")
    func forgets() throws {
        let (defaults, vault) = (TestFactory.defaults(), MemoryVault())
        let store = store(defaults, vault)
        try store.save(login)
        store.forgetUser()

        #expect(store.state == .loggedOut(lastUser: nil, hasEnded: false))
        #expect(self.store(defaults, vault).state == store.state)
        #expect(vault.read() == nil)
    }

    @Test("Late news about an old login doesn't touch the new one")
    func newerLogin() throws {
        let store = store(TestFactory.defaults(), MemoryVault())
        let newer = Login(user: TestFactory.sara, tokens: Tokens(access: "b", refresh: "s"))
        try store.save(newer)

        store.end(login)
        #expect(try store.renew(login, with: login) == false)
        #expect(try store.current() == newer)
    }

    @Test("A closed Keychain is not the end of a login")
    func unreadable() throws {
        struct ClosedVault: TokenVault {
            func read() throws -> Tokens? { throw AppError.unknown("closed") }
            func write(_ tokens: Tokens) throws { throw AppError.unknown("closed") }
            func clear() {}
        }
        let defaults = TestFactory.defaults()
        try store(defaults, MemoryVault()).save(login)

        let store = store(defaults, ClosedVault())
        #expect(store.state == .loggedIn(TestFactory.sara))
        #expect(throws: AppError.self) { try store.current() }
        #expect(store.state == .loggedIn(TestFactory.sara))
    }

    private nonisolated static let hasKeychain: Bool = {
        let vault = KeychainTokenVault(service: "NoteMindTests.probe")
        defer { vault.clear() }
        return (try? vault.write(Tokens(access: "a", refresh: "r"))) != nil
    }()

    @Test("The Keychain keeps, replaces and forgets", .enabled(if: hasKeychain))
    func keychain() throws {
        let vault = KeychainTokenVault(service: "NoteMindTests.\(UUID().uuidString)")
        defer { vault.clear() }
        #expect(try vault.read() == nil)
        try vault.write(Tokens(access: "1", refresh: "1"))
        try vault.write(Tokens(access: "2", refresh: "2"))
        #expect(try vault.read() == Tokens(access: "2", refresh: "2"))
        vault.clear()
        #expect(try vault.read() == nil)
    }
}
