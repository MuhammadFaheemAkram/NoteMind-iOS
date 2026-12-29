//
//  AccountUseCases.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
struct SignUpUseCase {
    private let repository: any AccountRepository

    init(repository: any AccountRepository) {
        self.repository = repository
    }

    func callAsFunction(
        name: String, email: String, password: String, inviteCode: String, mayRemoveNotes: Bool = false
    ) async throws {
        try repository.checkOwner(email: email, mayRemoveNotes: mayRemoveNotes)
        try await repository.signUp(
            name: name.trimmed,
            email: email.asAddress,
            // Not trimmed: a space can be part of a password.
            password: password,
            inviteCode: inviteCode.isBlank ? nil : inviteCode.trimmed
        )
    }
}

@MainActor
struct LogInUseCase {
    private let repository: any AccountRepository

    init(repository: any AccountRepository) {
        self.repository = repository
    }

    func callAsFunction(email: String, password: String, mayRemoveNotes: Bool = false) async throws {
        try repository.checkOwner(email: email, mayRemoveNotes: mayRemoveNotes)
        try await repository.logIn(email: email.asAddress, password: password)
    }
}

@MainActor
struct LogOutUseCase {
    private let repository: any AccountRepository

    init(repository: any AccountRepository) {
        self.repository = repository
    }

    func callAsFunction() async {
        await repository.logOut()
    }
}

@MainActor
struct DeleteAccountUseCase {
    private let repository: any AccountRepository

    init(repository: any AccountRepository) {
        self.repository = repository
    }

    func callAsFunction(password: String) async throws {
        try await repository.deleteAccount(password: password)
    }
}

private extension AccountRepository {

    /// Before anything is sent: a sign up that is not wanted would leave an account behind.
    func checkOwner(email: String, mayRemoveNotes: Bool) throws {
        guard !mayRemoveNotes, let owner = ownerOfNotes(besides: email.asAddress) else { return }
        throw NotesOfSomebodyElse(owner: owner)
    }
}

private extension String {
    var asAddress: String { trimmed.lowercased() }
}
