//
//  StubServer.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

@testable import NoteMind

/// Plays answers to `URLSession` without a network. Every stub has its own host name, so
/// tests can run at the same time without hearing each other.
final class StubServer: Sendable {

    struct Answer: Sendable {
        var status = 200
        /// `URLSession` holds back the first bytes of an answer without a content type.
        var headers = ["Content-Type": "text/event-stream"]
        /// What arrives, piece by piece, the way a network cuts it.
        var pieces: [Data] = []
        var end = End.normal

        enum End: Sendable {
            case normal
            case connectionLost
            /// Sends nothing more and stays open, until the app closes the connection.
            case never
        }

        static func json(_ data: Data, status: Int = 200) -> Answer {
            Answer(status: status, pieces: [data])
        }

        static let noConnection = Answer(status: 0)
        static let silence = Answer(status: -1)
    }

    struct Request: Sendable {
        let method: String
        let path: String
        let token: String?
        let contentType: String?
        let body: Data
    }

    let config: ServerConfig
    let session = NoteMindAPI.makeSession(protocolClasses: [StubProtocol.self])
    private let host: String

    init(_ respond: @escaping @Sendable (Request) -> Answer) {
        host = "\(UUID().uuidString.lowercased()).test"
        config = ServerConfig(baseURL: URL(string: "https://\(host)/notemind"))
        StubProtocol.hosts.withLock { $0[host] = StubProtocol.Host(respond: respond) }
    }

    deinit { StubProtocol.hosts.withLock { _ = $0.removeValue(forKey: host) } }

    var requests: [Request] { StubProtocol.hosts.withLock { $0[host]?.requests ?? [] } }

    /// Connections that the app closed before their answer was complete.
    var closedEarly: Int { StubProtocol.hosts.withLock { $0[host]?.closedEarly ?? 0 } }

    func requests(to path: String) -> [Request] {
        requests.filter { $0.path == "/notemind/api/v1/\(path)" }
    }
}

final class StubProtocol: URLProtocol, @unchecked Sendable {

    struct Host: Sendable {
        let respond: @Sendable (StubServer.Request) -> StubServer.Answer
        var requests: [StubServer.Request] = []
        var closedEarly = 0
    }

    static let hosts = Locked<[String: Host]>([:])
    private var isFinished = false

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let name = url.host() else { return }
        let received = StubServer.Request(
            method: request.httpMethod ?? "",
            path: url.path(),
            token: request.value(forHTTPHeaderField: "Authorization"),
            contentType: request.value(forHTTPHeaderField: "Content-Type"),
            body: Self.body(of: request)
        )
        let respond = Self.hosts.withLock { hosts in
            hosts[name]?.requests.append(received)
            return hosts[name]?.respond
        }
        guard let answer = respond?(received), answer.status != 0 else {
            return fail(.notConnectedToInternet)
        }
        guard answer.status > 0 else { return }

        client?.urlProtocol(
            self,
            didReceive: HTTPURLResponse(
                url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers
            )!,
            cacheStoragePolicy: .notAllowed
        )
        for piece in answer.pieces { client?.urlProtocol(self, didLoad: piece) }
        switch answer.end {
        case .normal:
            isFinished = true
            client?.urlProtocolDidFinishLoading(self)
        case .connectionLost:
            // Later than the pieces, or `URLSession` drops them for the error.
            Thread.sleep(forTimeInterval: 0.05)
            fail(.networkConnectionLost)
        case .never:
            break
        }
    }

    override func stopLoading() {
        guard !isFinished, let name = request.url?.host() else { return }
        Self.hosts.withLock { $0[name]?.closedEarly += 1 }
    }

    private func fail(_ code: URLError.Code) {
        isFinished = true
        client?.urlProtocol(self, didFailWithError: URLError(code))
    }

    /// `URLSession` hands the body over as a stream, never as data.
    private static func body(of request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}

final class Locked<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) { self.value = value }

    func withLock<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.withLock { body(&value) }
    }
}

/// The Keychain needs a signed app, which CI doesn't build.
final class MemoryVault: TokenVault {
    private let tokens = Locked<Tokens?>(nil)

    init(_ tokens: Tokens? = nil) { self.tokens.withLock { $0 = tokens } }

    func read() -> Tokens? { tokens.withLock { $0 } }
    func write(_ tokens: Tokens) { self.tokens.withLock { $0 = tokens } }
    func clear() { tokens.withLock { $0 = nil } }
}

extension TestFactory {

    static let sara = User(id: "3c1d5a52", name: "Sara Ahmed", email: "sara.ahmed@example.com")

    static func defaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

    /// Logged in, with tokens called "old".
    @MainActor
    static func makeLoginStore(_ server: StubServer, isLoggedIn: Bool = true) throws -> LoginStore {
        let store = LoginStore(server: server.config, defaults: defaults(), vault: MemoryVault())
        if isLoggedIn {
            try store.save(Login(user: sara, tokens: Tokens(access: "old", refresh: "old-refresh")))
        }
        return store
    }

    @MainActor
    static func makeAPI(
        _ server: StubServer,
        logins: LoginStore? = nil,
        startLimit: Duration = .seconds(15)
    ) throws -> NoteMindAPI {
        NoteMindAPI(
            server: server.config,
            logins: try logins ?? makeLoginStore(server),
            session: server.session,
            startLimit: startLimit
        )
    }

    /// An account repository with everything it touches.
    @MainActor
    static func makeAccounts(
        _ server: StubServer,
        logins: LoginStore,
        device: SwiftDataNoteRepository? = nil,
        settings: SettingsStore? = nil
    ) throws -> ServerAccountRepository {
        ServerAccountRepository(
            api: try makeAPI(server, logins: logins),
            logins: logins,
            device: try device ?? makeRepository(),
            settings: settings ?? SettingsStore(defaults: defaults())
        )
    }

    static func sessionJSON(access: String, refresh: String, user: User = sara) -> Data {
        Data("""
        {"access_token": "\(access)", "expires_in": 3600, "refresh_token": "\(refresh)",
         "refresh_expires_in": 2592000,
         "user": {"id": "\(user.id)", "name": "\(user.name)", "email": "\(user.email)", "ask_my_notes": false}}
        """.utf8)
    }
}
