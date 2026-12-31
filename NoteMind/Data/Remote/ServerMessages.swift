//
//  ServerMessages.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

// What goes to the server and comes back. The promises are in `contract/` of the API
// repository; a copy is in `NoteMindTests/Contract`. Unknown fields are ignored, because the
// server may add some.

struct ToolRequestDTO: Encodable, Sendable, Equatable {
    let tool: String
    let content: String
    var question: String?
    var maxPoints: Int?
}

/// One `data:` line of a stream.
struct TasksRequestDTO: Encodable, Sendable {
    let content: String
    /// A day such as "2027-03-03".
    let writtenOn: String
}

struct TasksDTO: Decodable, Sendable {

    struct TaskDTO: Decodable, Sendable {
        let title: String
        let quote: String
        let dueText: String?
        let dueDate: String?
    }

    let tasks: [TaskDTO]
}

struct StreamEventDTO: Decodable, Sendable, Equatable {

    /// A note that was found for a question to all notes.
    struct SourceDTO: Decodable, Sendable, Equatable {
        /// Its number in the answer, such as [1].
        let n: Int
        let localId: String
        let title: String
        let snippet: String
    }

    var sources: [SourceDTO]?
    var delta: String?
    var done: Bool?
    /// Next to `done`, for a rating. `null` when the server could not save the answer.
    var id: String?
    /// An error code. It is the last event, and the status was 200 all the same.
    var error: String?
}

struct ErrorBodyDTO: Decodable, Sendable {
    let code: String?
}

struct SignUpDTO: Encodable, Sendable {
    let name: String
    let email: String
    let password: String
    var inviteCode: String?
}

struct LogInDTO: Encodable, Sendable {
    let email: String
    let password: String
}

struct RefreshTokenDTO: Encodable, Sendable {
    let refreshToken: String
}

/// The answer to a sign up, a login and a refresh.
struct SessionDTO: Decodable, Sendable {

    struct UserDTO: Decodable, Sendable {
        let id: String
        let name: String
        let email: String
        let askMyNotes: Bool
    }

    let accessToken: String
    let refreshToken: String
    let user: UserDTO

    var login: Login {
        Login(
            user: User(id: user.id, name: user.name, email: user.email),
            tokens: Tokens(access: accessToken, refresh: refreshToken)
        )
    }
}

struct NotesDTO: Decodable, Sendable {

    struct NoteDTO: Decodable, Sendable {
        let localId: String
        let title: String
        let content: String
        let createdAt: String
        let updatedAt: String
        let transcript: String?
    }

    let notes: [NoteDTO]
}

struct NoteToSaveDTO: Encodable, Sendable {
    let title: String
    let content: String
    let createdAt: String
    let updatedAt: String
    /// `nil` is left out. Then the server keeps the words that it has.
    let transcript: String?
}

struct VoiceNoteDTO: Decodable, Sendable {
    let title: String
    let content: String
    let transcript: String
}

struct PasswordDTO: Encodable, Sendable {
    let password: String
}

struct AllowDTO: Encodable, Sendable {
    let on: Bool
}

struct AskRequestDTO: Encodable, Sendable {

    struct TurnDTO: Encodable, Sendable {
        let question: String
        let answer: String
    }

    let question: String
    var history: [TurnDTO]?
}

struct RatingDTO: Encodable, Sendable {

    let rating: String?

    private enum CodingKeys: String, CodingKey { case rating }

    /// Swift leaves out a `nil`, but here the `null` is the message: take my rating back.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rating, forKey: .rating)
    }
}

/// Times on the wire, such as `2027-03-03T10:15:00Z`. The server leaves out a fraction of zero,
/// and otherwise gives six digits.
enum ServerTime {

    static func string(from date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    static func date(from string: String) -> Date? {
        guard let parts = string.wholeMatch(of: /(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(\.\d+)?Z/),
              let seconds = try? Date("\(parts.1)Z", strategy: .iso8601)
        else { return nil }
        return seconds.addingTimeInterval(parts.2.flatMap { Double("0\($0)") } ?? 0)
    }
}

enum ServerJSON {

    static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data)
    }
}
