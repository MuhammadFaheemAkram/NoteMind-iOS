//
//  VoiceNoteViewModelTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 31/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
@Suite(.serialized)
struct VoiceNoteViewModelTests {

    nonisolated private static let note = VoiceNote(
        title: "Meeting", body: "Nadia ke saath meeting.", transcript: "نادیہ کے ساتھ meeting"
    )

    @MainActor
    private final class FakeRecorder: VoiceRecorder {
        var onInterruption: (() -> Void)?
        var isAllowed = true
        var isBroken = false
        var isTooShort = false
        private(set) var isRunning = false
        private(set) var hasFile = false
        private(set) var starts = 0

        func askForMicrophone() async -> Bool { isAllowed }

        func start() throws {
            if isBroken { throw MicrophoneRecorder.Failure.microphoneInUse }
            starts += 1
            isRunning = true
            hasFile = true
        }

        func stop() -> URL? {
            isRunning = false
            if isTooShort { hasFile = false }
            return hasFile ? URL(filePath: "/voice-note.m4a") : nil
        }

        func discard() {
            isRunning = false
            hasFile = false
        }
    }

    private final class FakeWriter: VoiceRepository {
        let answer = Locked<Result<VoiceNote, any Error>>(.success(VoiceNoteViewModelTests.note))
        let calls = Locked(0)

        func write(recording: URL) async throws -> VoiceNote {
            calls.withLock { $0 += 1 }
            return try answer.withLock { $0 }.get()
        }

        func fail(_ error: any Error) { answer.withLock { $0 = .failure(error) } }
    }

    /// The clock of the test, so three minutes take no time.
    @MainActor
    private final class Seconds {
        var left = 0

        func wait() async throws {
            while left == 0 {
                try Task.checkCancellation()
                await Task.yield()
            }
            left -= 1
        }
    }

    @MainActor
    private struct Screen {
        let viewModel: VoiceNoteViewModel
        let recorder = FakeRecorder()
        let writer = FakeWriter()
        let seconds = Seconds()
        let settings = SettingsStore(defaults: TestFactory.defaults())
        let notes: SwiftDataNoteRepository

        init(engine: AIEngine = .server, saveTo server: AccountServer? = nil) throws {
            settings.aiEngine = engine
            notes = try TestFactory.makeRepository()
            var repository: any NoteRepository = notes
            if let server {
                let logins = try TestFactory.makeLoginStore(server.stub)
                let api = try TestFactory.makeAPI(server.stub, logins: logins)
                repository = ServerFirstNoteRepository(
                    device: notes, account: AccountNotes(api: api), logins: logins, clock: FixedClock()
                )
            }
            viewModel = VoiceNoteViewModel(
                recorder: recorder,
                writeVoiceNote: WriteVoiceNoteUseCase(repository: writer),
                createNote: CreateNoteUseCase(repository: repository),
                settings: settings,
                waitOneSecond: seconds.wait
            )
        }

        func record(for count: Int) async {
            await viewModel.record()
            seconds.left = count
            await waitUntil(turns: 100_000) { viewModel.step == .recording(seconds: count) }
        }

        func waitForReview() async {
            await waitUntil(turns: 100_000) { if case .review = viewModel.step { true } else { false } }
        }

        var saved: [AccountNote] { get throws { try notes.accountNotes(onlyUnsaved: false) } }
    }

    // MARK: - From talking to a note

    @Test("A recording becomes a note only when the user saves it")
    func wholeWay() async throws {
        let screen = try Screen()
        await screen.record(for: 5)
        #expect(screen.viewModel.step == .recording(seconds: 5))

        screen.viewModel.finishRecording()
        #expect(screen.viewModel.step == .writing)
        await screen.waitForReview()

        #expect(screen.viewModel.step == .review(transcript: Self.note.transcript))
        #expect(!screen.recorder.hasFile)
        #expect(try screen.saved.isEmpty)
        #expect(screen.viewModel.hasSomethingToLose)

        screen.viewModel.body = "Hina ke saath meeting."
        await screen.viewModel.save()

        let saved = try #require(try screen.saved.first)
        #expect(saved.title == "Meeting")
        #expect(saved.body == "Hina ke saath meeting.")
        // With the mistakes of the AI in it: that is what they are for.
        #expect(saved.transcript == Self.note.transcript)
        #expect(screen.viewModel.didSave)
        #expect(!screen.viewModel.hasSomethingToLose)
    }

    @Test("After three minutes the note is written")
    func limit() async throws {
        let screen = try Screen()
        await screen.record(for: VoiceNoteViewModel.maxSeconds - 1)
        #expect(screen.recorder.isRunning)

        screen.seconds.left = 1
        await screen.waitForReview()

        #expect(!screen.recorder.isRunning)
        #expect(screen.writer.calls.withLock { $0 } == 1)
    }

    // MARK: - What can go wrong

    @Test("Nothing is recorded until the user chooses the real AI")
    func needsRealAI() async throws {
        let screen = try Screen(engine: .onDevice)
        #expect(screen.viewModel.needsRealAI)
        await screen.viewModel.record()
        #expect(screen.recorder.starts == 0)

        screen.settings.aiEngine = .server
        #expect(!screen.viewModel.needsRealAI)
        await screen.viewModel.record()
        #expect(screen.recorder.starts == 1)
        screen.viewModel.discard()
    }

    @Test("Without the microphone the screen says so")
    func refused() async throws {
        let screen = try Screen()
        screen.recorder.isAllowed = false
        await screen.viewModel.record()
        #expect(screen.viewModel.isMicrophoneRefused)
        #expect(screen.recorder.starts == 0)
        #expect(!screen.viewModel.hasSomethingToLose)
    }

    @Test("After an error the same recording can be sent again")
    func again() async throws {
        let screen = try Screen()
        screen.writer.fail(ServerError.noConnection)
        await screen.record(for: 5)
        screen.viewModel.finishRecording()
        await waitUntil(turns: 100_000) { screen.viewModel.step != .writing }
        #expect(screen.viewModel.step == .recorded(message: ServerError.noConnection.message))
        #expect(screen.recorder.hasFile)

        screen.writer.answer.withLock { $0 = .success(Self.note) }
        screen.viewModel.write()
        await screen.waitForReview()

        #expect(screen.viewModel.title == "Meeting")
        #expect(screen.recorder.starts == 1)
        #expect(screen.writer.calls.withLock { $0 } == 2)
    }

    @Test("Silence can only be recorded again")
    func silence() async throws {
        let screen = try Screen()
        screen.writer.fail(NoSpeechError())
        await screen.record(for: 5)
        screen.viewModel.finishRecording()
        await waitUntil(turns: 100_000) { screen.viewModel.step != .writing }

        #expect(screen.viewModel.step == .ready(message: NoSpeechError().localizedDescription))
        #expect(!screen.recorder.hasFile)
        screen.viewModel.write()
        #expect(screen.writer.calls.withLock { $0 } == 1)
    }

    @Test("Leaving the app or a phone call keeps the recording and sends nothing", arguments: [true, false])
    func stopped(byLeaving: Bool) async throws {
        let screen = try Screen()
        screen.viewModel.appLeft()
        #expect(screen.viewModel.step == .ready())

        await screen.record(for: 5)
        if byLeaving { screen.viewModel.appLeft() } else { screen.recorder.onInterruption?() }
        await settle()

        guard case .recorded(let message) = screen.viewModel.step else {
            Issue.record("The recording is gone")
            return
        }
        #expect(message.hasSuffix("It is still here."))
        #expect(screen.recorder.hasFile)
        #expect(screen.writer.calls.withLock { $0 } == 0)

        screen.viewModel.write()
        await screen.waitForReview()
        #expect(screen.viewModel.title == "Meeting")
    }

    @Test("Throwing away, too short and no microphone go back to the start")
    func backToStart() async throws {
        let screen = try Screen()
        await screen.record(for: 5)
        screen.viewModel.cancelRecording()
        #expect(screen.viewModel.step == .ready())
        #expect(!screen.recorder.hasFile)

        screen.recorder.isTooShort = true
        await screen.viewModel.record()
        screen.viewModel.finishRecording()
        #expect(screen.viewModel.step == .ready(message: VoiceNoteViewModel.nothingRecorded))

        screen.recorder.isBroken = true
        await screen.viewModel.record()
        #expect(screen.viewModel.step == .ready(message: "The microphone can't be used now. Is another app using it?"))
        #expect(screen.writer.calls.withLock { $0 } == 0)
    }

    @Test("Without a connection the note stays on the screen, and is saved once")
    func saveFails() async throws {
        let server = AccountServer()
        let screen = try Screen(saveTo: server)
        await screen.record(for: 5)
        screen.viewModel.finishRecording()
        await screen.waitForReview()
        screen.viewModel.title = "My title"

        server.fail { _ in .noConnection }
        await screen.viewModel.save()
        #expect(screen.viewModel.saveErrorMessage?.hasPrefix("Not saved.") == true)
        #expect(!screen.viewModel.didSave)
        #expect(screen.viewModel.title == "My title")

        server.fail(nil)
        await screen.viewModel.save()
        #expect(screen.viewModel.didSave)
        #expect(server.ids.count == 1)
        #expect(Set(server.stub.requests.map(\.path)).count == 1)
    }

    @Test("A note without a title or a text isn't saved", arguments: [("", "Text"), ("Title", " \n")])
    func blank(title: String, body: String) async throws {
        let screen = try Screen()
        await screen.record(for: 1)
        screen.viewModel.finishRecording()
        await screen.waitForReview()
        screen.viewModel.title = title
        screen.viewModel.body = body

        await screen.viewModel.save()

        #expect(!screen.viewModel.canSave)
        #expect(try screen.saved.isEmpty)
    }
}
