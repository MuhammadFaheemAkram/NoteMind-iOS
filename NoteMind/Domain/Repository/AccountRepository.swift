//
//  AccountRepository.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
protocol AccountRepository {
    func signUp(name: String, email: String, password: String, inviteCode: String?) async throws
    func logIn(email: String, password: String) async throws
    /// Never fails: without a connection the device forgets the login all the same.
    func logOut() async
}
