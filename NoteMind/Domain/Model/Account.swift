//
//  Account.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

struct User: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let email: String
}

enum AccountState: Sendable, Equatable {
    /// This build has no server address, so there is nothing to log in to.
    case noServer
    /// - Parameters:
    ///   - lastUser: who was logged in before, if anybody.
    ///   - hasEnded: the server ended the login, not the user.
    case loggedOut(lastUser: User?, hasEnded: Bool)
    case loggedIn(User)

    /// Whose notes are on this device.
    var user: User? {
        switch self {
        case .noServer: nil
        case .loggedOut(let lastUser, _): lastUser
        case .loggedIn(let user): user
        }
    }
}

/// The user has to say yes first, because the notes of `owner` would be removed.
struct NotesOfSomebodyElse: Error, Equatable {
    let owner: User
}

/// The same rules as the server and the Android app, so that a mistake shows before a request.
enum AccountValidator {

    static let maxNameLength = 50
    static let minPasswordLength = 8
    static let maxPasswordLength = 128

    static func nameError(_ name: String) -> String? {
        if name.isBlank { return "Name is required" }
        if name.trimmed.unicodeScalars.count > maxNameLength {
            return "Name must be \(maxNameLength) characters or fewer"
        }
        return nil
    }

    /// Only finds typing mistakes. Which addresses are real, only the server can say.
    static func emailError(_ email: String) -> String? {
        if email.isBlank { return "Email is required" }
        guard email.trimmed.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil else {
            return "This is not an email address"
        }
        return nil
    }

    static func newPasswordError(_ password: String) -> String? {
        // The server counts code points. `count` would see one character in an emoji of five.
        let length = password.unicodeScalars.count
        if length < minPasswordLength { return "Password must be at least \(minPasswordLength) characters" }
        if length > maxPasswordLength { return "Password must be \(maxPasswordLength) characters or fewer" }
        return nil
    }
}
