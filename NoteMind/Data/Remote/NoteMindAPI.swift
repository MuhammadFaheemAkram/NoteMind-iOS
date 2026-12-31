//
//  NoteMindAPI.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// How the app talks to the NoteMind server. Everything that goes wrong comes out as a
/// `ServerError` with words for the user, or as a `CancellationError` when it was stopped.
///
/// An actor, because a refresh token works only once: requests that are refused together have
/// to share one refresh, and an actor is where they meet.
actor NoteMindAPI {

    enum Method: String {
        case get = "GET", post = "POST", put = "PUT", delete = "DELETE"
    }

    private let server: ServerConfig
    private let logins: LoginStore
    private let session: URLSession
    /// How long a stream may take to *start*. `URLSession` has only one time limit, the longest
    /// silence, and that one has to be long because the AI can think for 20 seconds. Without
    /// this, a Wi-Fi without internet would keep the user waiting for a minute.
    private let startLimit: Duration

    private var renewal: (old: Login, task: Task<Login, any Error>)?

    init(
        server: ServerConfig,
        logins: LoginStore,
        session: URLSession = NoteMindAPI.makeSession(),
        startLimit: Duration = .seconds(15)
    ) {
        self.server = server
        self.logins = logins
        self.session = session
        self.startLimit = startLimit
    }

    /// `ephemeral`, so that no note, answer or token is written to a cache on disk.
    static func makeSession(protocolClasses: [AnyClass] = []) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.httpShouldSetCookies = false
        if !protocolClasses.isEmpty { configuration.protocolClasses = protocolClasses }
        return URLSession(configuration: configuration)
    }

    // MARK: - Requests

    /// The events of a stream. It ends after `done`; anything else is an error. Ending the
    /// consuming task closes the connection, and then the server stops its AI too.
    nonisolated func stream(
        _ path: String,
        body: some Encodable & Sendable
    ) -> AsyncThrowingStream<StreamEventDTO, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let bytes = try await self.open(path, body: ServerJSON.encode(body))
                    // The server ends the connection by itself after a whole answer. For every
                    // other way out of here, this does.
                    defer { bytes.task.cancel() }
                    try await Self.readEvents(of: bytes) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One request with one whole answer.
    /// - Parameters:
    ///   - login: only for a login that isn't saved yet. Otherwise it is the user who is
    ///     logged in.
    ///   - timeLimit: the longest silence. Saving a note is quick, so a bad connection shows
    ///     soon. The AI needs longer.
    @discardableResult
    func send(
        _ method: Method,
        _ path: String,
        body: (any Encodable & Sendable)? = nil,
        as login: Login? = nil,
        timeLimit: TimeInterval = 15
    ) async throws -> Data {
        let body = try body.map { try ServerJSON.encode($0) }
        func attempt(_ token: String) async throws -> Data {
            try await fetch(makeRequest(method, path, body: body, token: token, timeLimit: timeLimit))
        }
        if let login { return try await attempt(login.tokens.access) }
        return try await withToken(attempt)
    }

    /// The file is the whole body. The server works on it for up to 60 seconds in silence, and
    /// then says what is wrong. So the app waits a little longer than that.
    func sendFile(_ path: String, _ file: Data, type: String) async throws -> Data {
        try await withToken { token in
            try await fetch(makeRequest(.post, path, body: file, type: type, token: token, timeLimit: 75))
        }
    }

    /// For a sign up, a login, a refresh and a log out: requests that need no login.
    func sendWithoutLogin(_ path: String, body: some Encodable & Sendable) async throws -> Data {
        try await fetch(makeRequest(.post, path, body: ServerJSON.encode(body), token: nil))
    }

    // MARK: - Login

    private func open(_ path: String, body: Data) async throws -> URLSession.AsyncBytes {
        try await withToken { try await connect(makeRequest(.post, path, body: body, token: $0)) }
    }

    /// An access token works for an hour. When it is refused, the request is sent once more
    /// with a new one.
    private func withToken<Answer: Sendable>(
        _ attempt: (_ token: String) async throws -> Answer
    ) async throws -> Answer {
        guard server.isConfigured else { throw ServerError.noServer }
        guard let login = try await logins.current() else { throw ServerError.loginEnded }
        do {
            return try await attempt(login.tokens.access)
        } catch let error as ServerError where error.code == ServerError.unauthorized {
            let renewed = try await renew(login)
            return try await attempt(renewed.tokens.access)
        }
    }

    /// The task belongs to nobody on purpose. If a Stop could cancel it half way, the server
    /// would have used up the old refresh token and the new one would be lost, and the login
    /// with it.
    private func renew(_ old: Login) async throws -> Login {
        if let renewal, renewal.old == old { return try await renewal.task.value }
        let task = Task { try await self.fetchNewTokens(for: old) }
        renewal = (old, task)
        defer { if renewal?.old == old { renewal = nil } }
        return try await task.value
    }

    private func fetchNewTokens(for old: Login) async throws -> Login {
        guard let current = try await logins.current(), current.user.id == old.user.id else {
            throw ServerError.loginEnded
        }
        // Somebody else was faster.
        guard current == old else { return current }
        let new: Login
        do {
            let data = try await sendWithoutLogin(
                "api/v1/auth/refresh",
                body: RefreshTokenDTO(refreshToken: old.tokens.refresh)
            )
            new = try Self.session(from: data).login
        } catch let error as ServerError {
            // Only this is the end. Without a connection, the login is still good.
            if error.code == ServerError.unauthorized { await logins.end(old) }
            throw error
        }
        guard try await logins.renew(old, with: new) else { throw ServerError.loginEnded }
        return new
    }

    static func session(from data: Data) throws -> SessionDTO {
        guard let session = try? ServerJSON.decode(SessionDTO.self, from: data) else {
            throw ServerError(message: "The server could not answer. Try again.")
        }
        return session
    }

    // MARK: - Connection

    private func makeRequest(
        _ method: Method,
        _ path: String,
        body: Data?,
        type: String = "application/json",
        token: String?,
        timeLimit: TimeInterval? = nil
    ) throws -> URLRequest {
        guard let baseURL = server.baseURL else { throw ServerError.noServer }
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method.rawValue
        if let body {
            request.httpBody = body
            request.setValue(type, forHTTPHeaderField: "Content-Type")
        }
        if let timeLimit { request.timeoutInterval = timeLimit }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: request)
            try Self.check(response, body: data)
            return data
        } catch {
            throw Self.beforeAnswer(error)
        }
    }

    /// Waits for the first line of the answer, and says no when it is an error.
    private func connect(_ request: URLRequest) async throws -> URLSession.AsyncBytes {
        let session = session
        let startLimit = startLimit
        do {
            let (bytes, response) = try await withThrowingTaskGroup(
                of: (URLSession.AsyncBytes, URLResponse).self
            ) { group in
                group.addTask { try await session.bytes(for: request) }
                group.addTask {
                    try await Task.sleep(for: startLimit)
                    throw ServerError.noConnection
                }
                defer { group.cancelAll() }
                guard let first = try await group.next() else { throw CancellationError() }
                return first
            }
            if Self.isRefused(response) {
                var body = Data()
                for try await byte in bytes { body.append(byte) }
                try Self.check(response, body: body)
            }
            return bytes
        } catch {
            throw Self.beforeAnswer(error)
        }
    }

    private static func readEvents(
        of bytes: URLSession.AsyncBytes,
        onEvent: (StreamEventDTO) -> Void
    ) async throws {
        var reader = EventLineReader()
        do {
            for try await byte in bytes {
                guard let event = try reader.read(byte) else { continue }
                if let code = event.error { throw ServerError.aiFailed(code: code) }
                onEvent(event)
                if event.done == true { return }
            }
        } catch let error as ServerError {
            throw error
        } catch {
            throw isCancellation(error) ? CancellationError() : ServerError.interrupted
        }
        try Task.checkCancellation()
        // The connection closed politely, but the answer has no end.
        throw ServerError.interrupted
    }

    // MARK: - Errors

    private static func isRefused(_ response: URLResponse) -> Bool {
        !(200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private static func check(_ response: URLResponse, body: Data) throws {
        guard isRefused(response) else { return }
        let http = response as? HTTPURLResponse
        throw ServerError.refused(
            status: http?.statusCode ?? 0,
            code: try? ServerJSON.decode(ErrorBodyDTO.self, from: body).code,
            retryAfter: http?.value(forHTTPHeaderField: "Retry-After")
        )
    }

    private static func beforeAnswer(_ error: any Error) -> any Error {
        if error is ServerError { return error }
        return isCancellation(error) ? CancellationError() : ServerError.noConnection
    }

    private static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }
}
