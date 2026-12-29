//
//  AccountServer.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@testable import NoteMind

/// A server with one account, that remembers its notes like the real one.
final class AccountServer: Sendable {

    let user: User
    private let notes: Locked<[String: Data]>
    private let failing = Locked<(@Sendable (StubServer.Request) -> StubServer.Answer?)?>(nil)
    let stub: StubServer

    init(user: User = TestFactory.sara, notes: [String: Data] = [:]) {
        self.user = user
        let stored = Locked(notes)
        self.notes = stored
        let failing = failing
        stub = StubServer { request in
            if let answer = failing.withLock({ $0 })?(request) { return answer }
            let path = request.path.replacing("/notemind/api/v1/", with: "")
            let empty = StubServer.Answer(status: 204)
            switch (request.method, path) {
            case ("GET", "notes"):
                let all = stored.withLock { $0.map { id, body in Self.withID(id, body) } }
                return .json(Data("{\"notes\": [\(all.joined(separator: ","))]}".utf8))
            case ("PUT", let path) where path.hasPrefix("notes/"):
                stored.withLock { $0[String(path.dropFirst(6))] = request.body }
                return empty
            case ("DELETE", let path) where path.hasPrefix("notes/"):
                stored.withLock { _ = $0.removeValue(forKey: String(path.dropFirst(6))) }
                return empty
            case ("POST", "auth/login"), ("POST", "auth/register"), ("POST", "auth/refresh"):
                return .json(TestFactory.sessionJSON(access: "new", refresh: "new-refresh", user: user))
            default:
                return empty
            }
        }
    }

    /// What this answers comes before everything else. `nil` lets the request through.
    func fail(_ answer: (@Sendable (StubServer.Request) -> StubServer.Answer?)?) {
        failing.withLock { $0 = answer }
    }

    var ids: Set<String> { notes.withLock { Set($0.keys) } }

    func note(_ id: String) throws -> NSDictionary? {
        try notes.withLock { $0[id] }.map(Contract.object)
    }

    static func note(_ title: String, _ content: String = "") -> Data {
        Data("""
        {"title": "\(title)", "content": "\(content)",
         "created_at": "2027-03-03T10:00:00Z", "updated_at": "2027-03-03T10:15:00.250000Z"}
        """.utf8)
    }

    private static func withID(_ id: String, _ body: Data) -> String {
        "{\"local_id\": \"\(id)\"," + String(decoding: body, as: UTF8.self).trimmed.dropFirst()
    }
}
