//
//  ServerError.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// The server gave no complete answer. The message is for the user.
struct ServerError: LocalizedError, Equatable, Sendable {

    let message: String

    /// Set when trying again can't help right now, so the engine on the device should answer.
    /// Without it, the user decides.
    var fallbackReason: FallbackReason?

    /// The server's own error code. The app acts on codes, never on the words next to them.
    var code: String?

    var errorDescription: String? { message }

    static let unauthorized = "UNAUTHORIZED"
    static let notFound = "NOT_FOUND"
    static let noSpeech = "NO_SPEECH"
}

extension ServerError {

    static let noServer = ServerError(message: "This build has no server.", fallbackReason: .noAI)

    static let loginEnded = ServerError(
        message: "Your login has ended. Please log in again.",
        code: unauthorized
    )

    /// Says first what didn't happen.
    func withWords(_ failed: String) -> ServerError {
        ServerError(message: "\(failed) \(message)", fallbackReason: fallbackReason, code: code)
    }

    static let noteTooLong = ServerError(
        message: "A note can have 100,000 characters, and its title 1,000. This one is longer."
    )

    static let badAnswer = ServerError(message: "The AI gave no usable answer. Try again.")

    static let noConnection = ServerError(
        message: "The server can't be reached. Check your internet connection, then try again.",
        fallbackReason: .noConnection
    )

    static let interrupted = ServerError(
        message: "The connection was lost before the answer was finished. Try again."
    )

    static let textTooLong = ServerError(
        message: "This text is too long for the real AI.",
        fallbackReason: .tooLong
    )

    /// The server is there, but its AI gave no answer.
    static func aiFailed(code: String) -> ServerError {
        switch code {
        case "AI_BUSY":
            ServerError(
                message: "The AI is busy, or the free questions of today are used up. Try again later.",
                code: code
            )
        case "AI_BAD_ANSWER":
            ServerError(message: badAnswer.message, code: code)
        default:
            ServerError(message: "The AI stopped before it was finished. Try again.", code: code)
        }
    }

    /// The request was refused before an answer started.
    static func refused(status: Int, code: String?, retryAfter: String?) -> ServerError {
        switch (status, code) {
        case (_, unauthorized):
            loginEnded
        case (_, "EMAIL_TAKEN"):
            ServerError(message: "There is already an account with this email. Log in instead.", code: code)
        case (_, "WRONG_INVITE_CODE"):
            ServerError(
                message: "The invitation code is wrong. Ask the person who invited you.",
                code: code
            )
        case (_, "WRONG_PASSWORD"):
            ServerError(message: "The password is wrong.", code: code)
        case (_, "TOO_MANY_NOTES"):
            ServerError(message: "Your account is full. Delete a note first.", code: code)
        case (_, noSpeech):
            ServerError(message: NoSpeechError().localizedDescription, code: code)
        case (413, _):
            // Without a code when the web server in front of ours says no.
            ServerError(message: "This recording is too long for the server.", code: code)
        case (_, "UNSUPPORTED_RECORDING"):
            ServerError(message: "The server can't read this recording.", code: code)
        case (_, "UNAVAILABLE"):
            ServerError(message: "The server is not available now.", fallbackReason: .noAI, code: code)
        case (503, _), (_, "DAILY_LIMIT_REACHED"):
            ServerError(
                message: "The real AI is not available today.",
                fallbackReason: .noAI,
                code: code
            )
        case (429, _):
            ServerError(
                message: "Too many requests in one minute. Wait "
                    + (retryAfter.flatMap(Int.init).map { "\($0) seconds" } ?? "a moment")
                    + ", then try again.",
                code: code
            )
        case (502, let code?):
            aiFailed(code: code)
        default:
            ServerError(message: "The server could not answer. Try again.", code: code)
        }
    }
}
