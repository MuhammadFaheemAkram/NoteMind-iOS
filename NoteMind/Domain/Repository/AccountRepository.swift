//
//  AccountRepository.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
protocol AccountRepository {
    /// The user whose notes a login with `email` would remove from this device, if any.
    func ownerOfNotes(besides email: String) -> User?

    // Both fetch the notes of the account, and only then is the user logged in. Notes that are
    // only on this device go into the account first.

    func signUp(name: String, email: String, password: String, inviteCode: String?) async throws
    func logIn(email: String, password: String) async throws
    /// Never fails: without a connection the device forgets the login all the same.
    func logOut() async

    /// Deletes the account, everything in it, and everything on this device.
    func deleteAccount(password: String) async throws
}
