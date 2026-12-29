//
//  LoginStore.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// Who is logged in. The screens watch `state`; `NoteMindAPI` takes the tokens from here.
///
/// The tokens are in the Keychain. The user is in `UserDefaults`, and that is more than a
/// convenience: iOS keeps the Keychain when an app is deleted, but not its defaults. Tokens
/// without a user are therefore left over from an earlier installation and are thrown away.
@MainActor
@Observable
final class LoginStore {

    private enum Key {
        static let user = "account.user"
        static let hasEnded = "account.hasEnded"
        /// Every login since the notes are in the account has fetched them first.
        static let hasFetchedNotes = "account.hasFetchedNotes"
    }

    private(set) var state: AccountState

    private let defaults: UserDefaults
    private let vault: any TokenVault

    init(server: ServerConfig, defaults: UserDefaults = .standard, vault: any TokenVault = KeychainTokenVault()) {
        self.defaults = defaults
        self.vault = vault

        guard server.isConfigured else {
            state = .noServer
            return
        }
        guard let user = Self.savedUser(in: defaults) else {
            vault.clear()
            state = .loggedOut(lastUser: nil, hasEnded: false)
            return
        }
        // A login from before that. The notes are only here, and the next login saves them.
        guard defaults.bool(forKey: Key.hasFetchedNotes) else {
            vault.clear()
            state = .loggedOut(lastUser: user, hasEnded: true)
            return
        }
        // Not readable is not the same as gone: before the first unlock after a restart, the
        // Keychain is closed. Then the first request finds out.
        let hasTokens: Bool
        do { hasTokens = try vault.read() != nil } catch { hasTokens = true }
        state = hasTokens
            ? .loggedIn(user)
            : .loggedOut(lastUser: user, hasEnded: defaults.bool(forKey: Key.hasEnded))
    }

    func current() throws -> Login? {
        guard case .loggedIn(let user) = state else { return nil }
        guard let tokens = try vault.read() else {
            markEnded(user)
            return nil
        }
        return Login(user: user, tokens: tokens)
    }

    /// Call it last: the notes of this user have to be on the device already.
    func save(_ login: Login) throws {
        try vault.write(login.tokens)
        defaults.set(try JSONEncoder().encode(login.user), forKey: Key.user)
        defaults.removeObject(forKey: Key.hasEnded)
        defaults.set(true, forKey: Key.hasFetchedNotes)
        state = .loggedIn(login.user)
    }

    /// The next tokens of the same login. `false` when that login is over in the meantime.
    func renew(_ old: Login, with new: Login) throws -> Bool {
        guard try current() == old else { return false }
        try vault.write(new.tokens)
        return true
    }

    /// The server doesn't accept `login` any more. A newer login is left alone.
    func end(_ login: Login) {
        guard let current = try? current(), current == login else { return }
        vault.clear()
        markEnded(login.user)
    }

    func logOut() {
        guard case .loggedIn(let user) = state else { return }
        vault.clear()
        defaults.removeObject(forKey: Key.hasEnded)
        state = .loggedOut(lastUser: user, hasEnded: false)
    }

    /// Forgets the user too. The notes on this device must be gone before.
    func forgetUser() {
        logOut()
        defaults.removeObject(forKey: Key.user)
        defaults.removeObject(forKey: Key.hasEnded)
        state = .loggedOut(lastUser: nil, hasEnded: false)
    }

    private func markEnded(_ user: User) {
        defaults.set(true, forKey: Key.hasEnded)
        state = .loggedOut(lastUser: user, hasEnded: true)
    }

    private static func savedUser(in defaults: UserDefaults) -> User? {
        defaults.data(forKey: Key.user).flatMap { try? JSONDecoder().decode(User.self, from: $0) }
    }
}
