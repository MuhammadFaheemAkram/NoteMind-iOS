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

    func callAsFunction(name: String, email: String, password: String, inviteCode: String) async throws {
        try await repository.signUp(
            name: name.trimmed,
            email: email.trimmed.lowercased(),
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

    func callAsFunction(email: String, password: String) async throws {
        try await repository.logIn(email: email.trimmed.lowercased(), password: password)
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
