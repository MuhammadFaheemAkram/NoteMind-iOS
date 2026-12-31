//
//  VoiceNoteViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import Foundation

@MainActor
@Observable
final class VoiceNoteViewModel {

    /// Where the user is on the way from talking to a saved note.
    enum Step: Equatable {
        case ready(message: String? = nil)
        case recording(seconds: Int)
        /// There is a recording, but no note yet. The message says why.
        case recorded(message: String)
        case writing
        case review(transcript: String)
    }

    static let maxSeconds = 180
    static let nothingRecorded = "Nothing was recorded. Try again, a little longer."

    private(set) var step: Step = .ready()

    /// Only the Settings app can change this, because iOS asks once.
    private(set) var isMicrophoneRefused = false

    /// For the review. The AI wrote them, and the user can change them.
    var title = ""
    var body = ""
    private(set) var isSaving = false
    private(set) var didSave = false
    private(set) var saveErrorMessage: String?

    var needsRealAI: Bool { settings.aiEngine != .server }

    /// Leaving now would lose what the user said.
    var hasSomethingToLose: Bool {
        if case .ready = step { return false }
        return !didSave
    }

    var canSave: Bool { !title.isBlank && !body.isBlank && !isSaving }

    /// Stays the same when saving fails, so that a second try makes no second note.
    private let noteID = UUID()
    private var recording: URL?
    private var timer: Task<Void, Never>?
    private var writing: Task<Void, Never>?

    private let recorder: any VoiceRecorder
    private let writeVoiceNote: WriteVoiceNoteUseCase
    private let createNote: CreateNoteUseCase
    private let settings: SettingsStore
    private let waitOneSecond: @MainActor () async throws -> Void

    init(
        recorder: any VoiceRecorder,
        writeVoiceNote: WriteVoiceNoteUseCase,
        createNote: CreateNoteUseCase,
        settings: SettingsStore,
        waitOneSecond: @escaping @MainActor () async throws -> Void = { try await Task.sleep(for: .seconds(1)) }
    ) {
        self.recorder = recorder
        self.writeVoiceNote = writeVoiceNote
        self.createNote = createNote
        self.settings = settings
        self.waitOneSecond = waitOneSecond
    }

    convenience init(environment: AppEnvironment) {
        self.init(
            recorder: MicrophoneRecorder(),
            writeVoiceNote: environment.writeVoiceNote,
            createNote: environment.createNote,
            settings: environment.settingsStore
        )
    }

    // MARK: - Recording

    /// Also for recording again: the old recording is gone then.
    func record() async {
        guard !needsRealAI, canStart else { return }
        isMicrophoneRefused = await !recorder.askForMicrophone()
        // A second tap can have started one while the question was on the screen.
        guard !isMicrophoneRefused, canStart else { return }

        recording = nil
        recorder.onInterruption = { [weak self] in
            self?.keepRecording("The recording stopped, because something else needed the microphone.")
        }
        do {
            try recorder.start()
        } catch {
            step = .ready(message: error.localizedDescription)
            return
        }
        step = .recording(seconds: 0)
        timer = Task { [weak self, waitOneSecond] in
            for second in 1...Self.maxSeconds {
                do { try await waitOneSecond() } catch { return }
                guard let self, !Task.isCancelled else { return }
                step = .recording(seconds: second)
            }
            self?.finishRecording()
        }
    }

    func finishRecording() {
        guard stopRecorder() else { return }
        write()
    }

    /// iOS stops the app when nobody sees it. So this is the end of the recording.
    func appLeft() {
        keepRecording("The recording stopped when you left the app.")
    }

    func cancelRecording() {
        guard case .recording = step else { return }
        discard()
        step = .ready()
    }

    /// The screen is gone.
    func discard() {
        timer?.cancel()
        writing?.cancel()
        recording = nil
        recorder.discard()
    }

    private var canStart: Bool {
        switch step {
        case .ready, .recorded: true
        case .recording, .writing, .review: false
        }
    }

    private func keepRecording(_ reason: String) {
        guard stopRecorder() else { return }
        step = .recorded(message: "\(reason) It is still here.")
    }

    /// `false` when there is no recording to go on with.
    private func stopRecorder() -> Bool {
        guard case .recording = step else { return false }
        timer?.cancel()
        recording = recorder.stop()
        if recording == nil { step = .ready(message: Self.nothingRecorded) }
        return recording != nil
    }

    // MARK: - Writing

    /// Also for the same recording once more, after an error.
    func write() {
        guard let recording, step != .writing else { return }
        step = .writing
        writing = Task { [weak self, writeVoiceNote] in
            do {
                let note = try await writeVoiceNote(recording: recording)
                guard !Task.isCancelled else { return }
                self?.show(note)
            } catch is CancellationError {
                return
            } catch let error as NoSpeechError {
                self?.discard()
                self?.step = .ready(message: error.localizedDescription)
            } catch {
                self?.step = .recorded(message: error.localizedDescription)
            }
        }
    }

    private func show(_ note: VoiceNote) {
        recording = nil
        recorder.discard()
        title = note.title
        body = note.body
        step = .review(transcript: note.transcript)
    }

    // MARK: - Saving

    func save() async {
        guard case .review(let transcript) = step, canSave else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await createNote(id: noteID, title: title, body: body, transcript: transcript)
            didSave = true
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }

    func dismissSaveError() {
        saveErrorMessage = nil
    }
}
