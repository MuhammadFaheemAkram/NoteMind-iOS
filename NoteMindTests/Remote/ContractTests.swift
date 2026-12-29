//
//  ContractTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// The app against what the real server sends and expects.
@MainActor
struct ContractTests {

    private func note(_ content: String = "Login ke liye OTP use karenge.") -> Note {
        TestFactory.note(title: "Client call", body: content)
    }

    /// Runs the real AI service against one recorded stream.
    private func play(
        _ file: String,
        _ capability: AICapability,
        content: String = "Login ke liye OTP use karenge.",
        cutAt size: Int = 7,
        end: StubServer.Answer.End = .normal
    ) async throws -> (text: String, error: (any Error)?, server: StubServer) {
        let pieces = Contract.pieces(try Contract.data("streams/\(file)"), size: size)
        let server = StubServer { _ in StubServer.Answer(pieces: pieces, end: end) }
        let service = RemoteAIService(api: try TestFactory.makeAPI(server))
        var text = ""
        do {
            for try await piece in service.run(capability, on: note(content)) {
                #expect(piece.source == .server)
                text += piece.text
            }
            return (text, nil, server)
        } catch {
            return (text, error, server)
        }
    }

    // MARK: - Requests

    @Test("Each capability sends exactly the recorded request", arguments: [
        ("summary", AICapability.summarize(maxPoints: 3)),
        ("action_items", .extractTasks),
        ("ask_one_note", .ask(question: "Login kaise hoga?"))
    ])
    func requests(file: String, capability: AICapability) async throws {
        let recorded = try Contract.object(Contract.data("requests/\(file).json"))
        let result = try await play("summary.sse", capability, content: #require(recorded["content"] as? String))

        let request = try #require(result.server.requests(to: "ai/stream").first)
        #expect(try Contract.object(request.body) == recorded)
        #expect(request.token == "Bearer old")
    }

    // MARK: - Streams

    @Test("A stream reads the same wherever the network cuts it", arguments: [1, 2, 3, 7, 64, 10_000])
    func summaryStream(size: Int) async throws {
        let result = try await play("summary.sse", .summarize(maxPoints: 3), cutAt: size)

        #expect(result.error == nil)
        #expect(result.text == "Login ke liye OTP use hoga, password (پاس ورڈ) nahi.\nAPI Friday tak ready.")
    }

    @Test("An answer about one note")
    func askStream() async throws {
        let result = try await play("ask_one_note.sse", .ask(question: "Login kaise hoga?"))

        #expect(result.error == nil)
        #expect(result.text == "OTP se, password nahi.")
    }

    @Test("No tasks is an answer, but no summary is an error")
    func emptyStream() async throws {
        let tasks = try await play("no_action_items.sse", .extractTasks)
        #expect(tasks.error == nil)
        #expect(tasks.text.isEmpty)

        let summary = try await play("no_action_items.sse", .summarize(maxPoints: 3))
        #expect(summary.error as? ServerError == .badAnswer)
    }

    @Test("Every broken stream is an error, and the text before it still arrives", arguments: [
        ("error_half_way.sse", "AI_UNAVAILABLE"),
        ("error_busy.sse", "AI_BUSY"),
        ("error_bad_answer.sse", "AI_BAD_ANSWER"),
        ("error_internal.sse", "INTERNAL_ERROR"),
        ("stops.sse", nil),
        ("stops_inside_an_event.sse", nil)
    ])
    func brokenStreams(file: String, code: String?) async throws {
        for end in [StubServer.Answer.End.normal, .connectionLost] {
            let result = try await play(file, .summarize(maxPoints: 3), end: end)
            let error = try #require(result.error as? ServerError)
            #expect(error.code == code)
            // The device may only take over before the first word, and this is after it.
            #expect(error.fallbackReason == nil)
        }
        let result = try await play(file, .summarize(maxPoints: 3))
        let hasText = String(decoding: try Contract.data("streams/\(file)"), as: UTF8.self).contains("delta")
        #expect(result.text.isEmpty != hasText)
    }

    @Test("A line separator inside an answer doesn't cut the event")
    func unusualLineEnds() async throws {
        let body = Data("data: {\"delta\": \"one\u{2028}two\u{85}three\"}\n\ndata: {\"done\": true}\n\n".utf8)
        let server = StubServer { _ in .json(body) }
        let service = RemoteAIService(api: try TestFactory.makeAPI(server))

        var text = ""
        for try await piece in service.run(.summarize(maxPoints: 3), on: note()) { text += piece.text }

        #expect(text == "one\u{2028}two\u{85}three")
    }

    // MARK: - Errors

    private struct RecordedError: Decodable {
        struct Body: Decodable { let code: String }
        let status: Int
        let headers: [String: String]
        let body: Body
    }

    @Test("Every recorded error has words, and only these let the device take over")
    func errors() async throws {
        var fallbacks: [String] = []
        let files = try Contract.names(in: "errors")
        #expect(files.count > 10)
        for file in files {
            let data = try Contract.data("errors/\(file)")
            let recorded = try JSONDecoder().decode(RecordedError.self, from: data)
            let body = try JSONSerialization.data(withJSONObject: Contract.object(data)["body"] ?? [:])
            let server = StubServer { _ in
                StubServer.Answer(status: recorded.status, headers: recorded.headers, pieces: [body])
            }
            let api = try TestFactory.makeAPI(server)

            let error = await #expect(throws: ServerError.self) {
                _ = try await api.sendWithoutLogin("anything", body: LogInDTO(email: "a", password: "b"))
            }
            #expect(error?.message.isEmpty == false)
            #expect(error?.code == recorded.body.code, "\(file)")
            if error?.fallbackReason != nil { fallbacks.append(file) }
        }
        #expect(fallbacks == [
            "429_DAILY_LIMIT_REACHED.json", "503_AI_UNAVAILABLE.json", "503_UNAVAILABLE.json"
        ])
    }

    @Test("Too many requests says how long to wait")
    func retryAfter() {
        let error = ServerError.refused(status: 429, code: "TOO_MANY_REQUESTS", retryAfter: "60")
        #expect(error.message.contains("60 seconds"))
    }

    // MARK: - Accounts

    @Test("Sign up and log in send the recorded requests and read the recorded answers")
    func accounts() async throws {
        let register = try Contract.data("answers/register.json")
        let logIn = try Contract.data("answers/login.json")
        let server = StubServer { $0.path.hasSuffix("register") ? .json(register, status: 201) : .json(logIn) }
        let logins = try TestFactory.makeLoginStore(server, isLoggedIn: false)
        let accounts = ServerAccountRepository(api: try TestFactory.makeAPI(server, logins: logins), logins: logins)

        let sent = try Contract.object(Contract.data("requests/register_with_code.json"))
        try await accounts.signUp(
            name: #require(sent["name"] as? String),
            email: #require(sent["email"] as? String),
            password: #require(sent["password"] as? String),
            inviteCode: sent["invite_code"] as? String
        )
        #expect(try Contract.object(#require(server.requests(to: "auth/register").first).body) == sent)
        #expect(try logins.current()?.user.email == "sara.ahmed@example.com")

        await accounts.logOut()
        let known = try Contract.object(Contract.data("requests/login.json"))
        try await accounts.logIn(
            email: #require(known["email"] as? String), password: #require(known["password"] as? String)
        )
        #expect(try Contract.object(#require(server.requests(to: "auth/login").first).body) == known)
        #expect(server.requests.allSatisfy { $0.token == nil })
    }
}
