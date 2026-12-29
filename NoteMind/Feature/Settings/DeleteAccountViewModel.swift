//
//  DeleteAccountViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@MainActor
@Observable
final class DeleteAccountViewModel {

    var password = "" { didSet { errorMessage = nil } }

    private(set) var errorMessage: String?
    private(set) var isWorking = false

    var canDelete: Bool { !password.isEmpty && !isWorking }

    private let deleteAccount: DeleteAccountUseCase

    init(deleteAccount: DeleteAccountUseCase) {
        self.deleteAccount = deleteAccount
    }

    /// Success needs no result here: the user is gone, and every screen with them.
    func delete() async {
        guard canDelete else { return }
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await deleteAccount(password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
