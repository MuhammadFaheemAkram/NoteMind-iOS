//
//  LoginViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
@Observable
final class LoginViewModel {

    var isSignUp = false {
        didSet { clearErrors() }
    }

    var name = "" { didSet { nameError = nil; errorMessage = nil } }
    var email = "" { didSet { emailError = nil; errorMessage = nil } }
    var password = "" { didSet { passwordError = nil; errorMessage = nil } }
    var inviteCode = "" { didSet { errorMessage = nil } }

    private(set) var nameError: String?
    private(set) var emailError: String?
    private(set) var passwordError: String?
    private(set) var errorMessage: String?
    private(set) var isWorking = false

    /// Set when the server ended the login, so the screen can say why it is there.
    let endedUser: User?

    private let signUp: SignUpUseCase
    private let logIn: LogInUseCase

    init(signUp: SignUpUseCase, logIn: LogInUseCase, account: AccountState) {
        self.signUp = signUp
        self.logIn = logIn
        if case .loggedOut(let lastUser, let hasEnded) = account {
            endedUser = hasEnded ? lastUser : nil
            email = lastUser?.email ?? ""
        } else {
            endedUser = nil
        }
    }

    convenience init(environment: AppEnvironment) {
        self.init(
            signUp: environment.signUp,
            logIn: environment.logIn,
            account: environment.loginStore.state
        )
    }

    /// Success needs no result here: the login store changes, and the root view with it.
    func submit() async {
        guard !isWorking else { return }
        nameError = isSignUp ? AccountValidator.nameError(name) : nil
        emailError = AccountValidator.emailError(email)
        passwordError = isSignUp
            ? AccountValidator.newPasswordError(password)
            : (password.isEmpty ? "Password is required" : nil)
        guard nameError == nil, emailError == nil, passwordError == nil else { return }

        errorMessage = nil
        isWorking = true
        defer { isWorking = false }
        do {
            if isSignUp {
                try await signUp(name: name, email: email, password: password, inviteCode: inviteCode)
            } else {
                try await logIn(email: email, password: password)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func clearErrors() {
        nameError = nil
        emailError = nil
        passwordError = nil
        errorMessage = nil
    }
}
