//
//  VoiceRepositoryTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 31/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// A recording on its way to the server, against the recorded answers.
@MainActor
struct VoiceRepositoryTests {

    private let sound = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0) })

    private func write(on server: StubServer) async throws -> VoiceNote {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        try sound.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        return try await ServerVoiceRepository(api: TestFactory.makeAPI(server)).write(recording: file)
    }

    private func server(error file: String) throws -> StubServer {
        let recorded = try Contract.object(Contract.data("errors/\(file).json"))
        let body = try JSONSerialization.data(withJSONObject: recorded["body"] ?? [:])
        let status = try #require(recorded["status"] as? Int)
        return StubServer { _ in .json(body, status: status) }
    }

    @Test("The file is the whole body, and the answer is a note")
    func writes() async throws {
        let answer = try Contract.data("answers/voice.json")
        let server = StubServer { _ in .json(answer) }

        let note = try await write(on: server)

        let expected = try Contract.object(Contract.data("requests/save_spoken_note.json"))
        #expect(note.title == expected["title"] as? String)
        #expect(note.body == expected["content"] as? String)
        #expect(note.transcript == expected["transcript"] as? String)
        let request = try #require(server.requests(to: "voice").first)
        #expect(request.method == "POST")
        #expect(request.contentType == "audio/m4a")
        #expect(request.token == "Bearer old")
        #expect(request.body == sound)
    }

    @Test("With a new token the file is sent once more")
    func renews() async throws {
        let answer = try Contract.data("answers/voice.json")
        let server = StubServer { request in
            if request.path.hasSuffix("refresh") {
                return .json(TestFactory.sessionJSON(access: "new", refresh: "new-refresh"))
            }
            return request.token == "Bearer new"
                ? .json(answer) : .json(Data(#"{"code": "UNAUTHORIZED"}"#.utf8), status: 401)
        }
        _ = try await write(on: server)
        #expect(server.requests(to: "voice").map(\.body) == [sound, sound])
    }

    @Test("Silence is its own error")
    func silence() async throws {
        let server = try server(error: "422_NO_SPEECH")
        await #expect(throws: NoSpeechError.self) { try await write(on: server) }
    }

    @Test("Errors say that the recording is still there", arguments: [
        ("413_RECORDING_TOO_LARGE", "too long"),
        ("415_UNSUPPORTED_RECORDING", "can't read"),
        ("502_AI_BUSY", "busy")
    ])
    func errors(file: String, words: String) async throws {
        let server = try server(error: file)
        let error = await #expect(throws: ServerError.self) { try await write(on: server) }
        #expect(error?.message.hasPrefix("Your recording is still here.") == true)
        #expect(error?.message.contains(words) == true)
    }

    @Test("A page of the web server and an older server have words too")
    func otherServers() async throws {
        let nginx = StubServer { _ in .json(Data("<html>413</html>".utf8), status: 413) }
        let tooLong = await #expect(throws: ServerError.self) { try await write(on: nginx) }
        #expect(tooLong?.message.contains("too long") == true)

        let old = try server(error: "404_NOT_FOUND")
        let unknown = await #expect(throws: ServerError.self) { try await write(on: old) }
        #expect(unknown?.message == "This server can't write voice notes yet.")
    }
}
