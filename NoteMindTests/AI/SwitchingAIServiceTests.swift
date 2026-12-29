//
//  SwitchingAIServiceTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

struct SwitchingAIServiceTests {

    private let note = TestFactory.note(title: "Call", body: "Ship the editor.")
    private let device = ScriptedAIService(pieces: ["from the ", "device"], source: .onDevice)

    private func run(
        server: ScriptedAIService,
        engine: AIEngine = .server
    ) async -> (text: String, source: AnswerSource?, error: ServerError?) {
        var text = ""
        var source: AnswerSource?
        do {
            let service = SwitchingAIService(onDevice: device, server: server)
            for try await piece in service.run(.extractTasks, on: note, options: AIRunOptions(engine: engine)) {
                text += piece.text
                source = piece.source
            }
            return (text, source, nil)
        } catch {
            return (text, source, error as? ServerError)
        }
    }

    @Test("The device answers unless the real AI was chosen")
    func chosen() async {
        let server = ScriptedAIService(pieces: ["from the server"])
        #expect(await run(server: server, engine: .onDevice).text == "from the device")

        let result = await run(server: server)
        #expect(result.text == "from the server")
        #expect(result.source == .server)
    }

    @Test("When trying again can't help, the device answers and says why", arguments: [
        ServerError.noConnection, .noServer, .textTooLong
    ])
    func fallsBack(error: ServerError) async {
        let result = await run(server: ScriptedAIService(error: error))
        #expect(result.text == "from the device")
        #expect(result.source == AnswerSource(engine: .onDevice, fallbackReason: error.fallbackReason))
        #expect(result.source?.fallbackNotice != nil)
    }

    @Test("When the user should decide, the error comes through", arguments: [
        ServerError.aiFailed(code: "AI_BUSY"), .loginEnded, .badAnswer
    ])
    func reports(error: ServerError) async {
        let result = await run(server: ScriptedAIService(error: error))
        #expect(result.text.isEmpty)
        #expect(result.error == error)
    }

    @Test("After the first words the device doesn't take over")
    func noMixing() async {
        let result = await run(server: ScriptedAIService(pieces: ["Half"], error: ServerError.noConnection))
        #expect(result.text == "Half")
        #expect(result.error == .noConnection)
    }

    @Test("Texts over the limits of the server are not sent")
    func limits() throws {
        // Five code points, but one `Character`: counted the way the server counts.
        let family = "👨‍👩‍👧"
        let long = TestFactory.note(title: "", body: String(repeating: family, count: 4_001))
        #expect(long.body.count < 20_000)
        #expect(throws: ServerError.textTooLong) { try RemoteAIService.request(for: .extractTasks, note: long) }
        #expect(throws: ServerError.textTooLong) {
            try RemoteAIService.request(for: .ask(question: String(repeating: "a", count: 501)), note: note)
        }
        _ = try RemoteAIService.request(for: .ask(question: String(repeating: "a", count: 500)), note: note)
    }

    @Test("Tasks follow the same rules")
    func tasks() async throws {
        func find(_ server: ScriptedAIService, _ engine: AIEngine = .server) async throws -> FoundTasks {
            try await SwitchingAIService(onDevice: device, server: server)
                .findTasks(in: note, options: AIRunOptions(engine: engine))
        }
        let ship = FoundTask(text: "Ship", quote: "Ship the editor", dueDay: "2027-03-05")
        #expect(try await find(ScriptedAIService(tasks: [ship])) == FoundTasks(tasks: [ship], source: .server))
        #expect(try await find(ScriptedAIService(tasks: [ship]), .onDevice).tasks.map(\.text) == ["from the device"])

        let standIn = try await find(ScriptedAIService(error: ServerError.noConnection))
        #expect(standIn.tasks.map(\.text) == ["from the device"])
        #expect(standIn.source?.fallbackReason == .noConnection)

        await #expect(throws: ServerError.loginEnded) {
            try await find(ScriptedAIService(error: ServerError.loginEnded))
        }
    }
}
