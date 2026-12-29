//
//  NoteMindAPITests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// Logins, limits and closed connections.
@MainActor
struct NoteMindAPITests {

    private nonisolated static let answer = Data("data: {\"delta\": \"Hello\"}\n\ndata: {\"done\": true}\n\n".utf8)
    private nonisolated static let refused = Data("{\"code\": \"UNAUTHORIZED\"}".utf8)

    private func ask(_ api: NoteMindAPI) async throws -> String {
        var text = ""
        for try await event in api.stream("api/v1/ai/stream", body: ToolRequestDTO(tool: "summary", content: "x")) {
            text += event.delta ?? ""
        }
        return text
    }

    /// Knows only the token "new". A refresh with "old-refresh" gives it.
    private func makeServer(refresh: StubServer.Answer? = nil) -> StubServer {
        StubServer { request in
            if request.path.hasSuffix("auth/refresh") {
                return refresh ?? .json(TestFactory.sessionJSON(access: "new", refresh: "new-refresh"))
            }
            return request.token == "Bearer new"
                ? .json(Self.answer)
                : .json(Self.refused, status: 401)
        }
    }

    // MARK: - Refresh

    @Test("An old access token is renewed once, and both new tokens are kept")
    func refreshes() async throws {
        let server = makeServer()
        let logins = try TestFactory.makeLoginStore(server)

        #expect(try await ask(TestFactory.makeAPI(server, logins: logins)) == "Hello")

        let refresh = try #require(server.requests(to: "auth/refresh").first)
        #expect(try Contract.object(refresh.body) == ["refresh_token": "old-refresh"])
        #expect(refresh.token == nil)
        #expect(try logins.current()?.tokens == Tokens(access: "new", refresh: "new-refresh"))
    }

    @Test("Requests that fail together share one refresh, because its token works only once")
    func sharesRefresh() async throws {
        let server = makeServer()
        let api = try TestFactory.makeAPI(server)

        let asking = (0..<8).map { _ in Task { try await self.ask(api) } }
        var answers: [String] = []
        for task in asking { answers.append(try await task.value) }

        #expect(answers == Array(repeating: "Hello", count: 8))
        #expect(server.requests(to: "auth/refresh").count == 1)
    }

    @Test("A refused refresh ends the login")
    func refusedRefresh() async throws {
        let server = makeServer(refresh: .json(Self.refused, status: 401))
        let logins = try TestFactory.makeLoginStore(server)
        let api = try TestFactory.makeAPI(server, logins: logins)

        await #expect(throws: ServerError.loginEnded) { _ = try await self.ask(api) }

        #expect(logins.state == .loggedOut(lastUser: TestFactory.sara, hasEnded: true))
    }

    @Test("A refresh without a connection doesn't end the login")
    func offlineRefresh() async throws {
        let server = makeServer(refresh: .noConnection)
        let logins = try TestFactory.makeLoginStore(server)
        let api = try TestFactory.makeAPI(server, logins: logins)

        await #expect(throws: ServerError.noConnection) { _ = try await self.ask(api) }

        #expect(logins.state == .loggedIn(TestFactory.sara))
        #expect(try logins.current()?.tokens.refresh == "old-refresh")
    }

    @Test("A new token that is refused too isn't renewed for ever")
    func refusedAgain() async throws {
        let server = StubServer { request in
            request.path.hasSuffix("auth/refresh")
                ? .json(TestFactory.sessionJSON(access: "other", refresh: "other"))
                : .json(Self.refused, status: 401)
        }
        let api = try TestFactory.makeAPI(server)

        await #expect(throws: ServerError.loginEnded) { _ = try await self.ask(api) }

        #expect(server.requests(to: "auth/refresh").count == 1)
        #expect(server.requests(to: "ai/stream").count == 2)
    }

    @Test("Without a login or a server, nothing is sent")
    func nothingSent() async throws {
        let server = makeServer()
        let loggedOut = try TestFactory.makeAPI(
            server, logins: TestFactory.makeLoginStore(server, isLoggedIn: false)
        )
        await #expect(throws: ServerError.loginEnded) { _ = try await self.ask(loggedOut) }

        let noServer = NoteMindAPI(
            server: .none,
            logins: LoginStore(server: .none, defaults: TestFactory.defaults(), vault: MemoryVault()),
            session: server.session
        )
        await #expect(throws: ServerError.noServer) { _ = try await self.ask(noServer) }
        #expect(server.requests.isEmpty)
    }

    // MARK: - Connection

    @Test("A server that doesn't start to answer counts as no connection")
    func startLimit() async throws {
        let server = StubServer { _ in .silence }
        let api = try TestFactory.makeAPI(server, startLimit: .milliseconds(50))

        await #expect(throws: ServerError.noConnection) { _ = try await self.ask(api) }
        #expect(await eventually { server.closedEarly == 1 })
    }

    @Test("Stopping closes the connection, so the server stops its AI too")
    func stopCloses() async throws {
        let first = Data("data: {\"delta\": \"Hello\"}\n\n".utf8)
        let server = StubServer { _ in StubServer.Answer(pieces: [first], end: .never) }
        let api = try TestFactory.makeAPI(server)
        let received = Locked("")

        let task = Task {
            for try await event in api.stream("api/v1/ai/stream", body: ToolRequestDTO(tool: "ask", content: "x")) {
                received.withLock { $0 += event.delta ?? "" }
            }
        }
        #expect(await eventually { received.withLock { $0 } == "Hello" })
        #expect(server.closedEarly == 0)
        task.cancel()

        #expect(await eventually { server.closedEarly == 1 })
    }

    /// `URLSession` works on its own threads, so yielding the main actor isn't enough here.
    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<300 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }
}
