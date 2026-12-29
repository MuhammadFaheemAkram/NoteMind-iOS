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
struct StreamEventDTO: Decodable, Sendable, Equatable {
    var delta: String?
    var done: Bool?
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
