//
//  MicrophoneRecorder.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import AVFoundation

/// Three minutes are about 0.8 MB, and the server takes 1 MB. A lower sample rate made the AI
/// hear a name wrong in a noisy recording, so only the bit rate is small.
///
/// Making one touches nothing, because SwiftUI may make a view model more than once for the same
/// screen. The file belongs to whoever calls `start()`.
@MainActor
final class MicrophoneRecorder: VoiceRecorder {

    enum Failure: LocalizedError {
        case microphoneInUse

        var errorDescription: String? { "The microphone can't be used now. Is another app using it?" }
    }

    private static let file = URL.temporaryDirectory.appending(path: "voice-note.m4a")

    /// Less than this is a tap by accident.
    private static let shortest: TimeInterval = 0.5

    private static let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 44_100,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 32_000
    ]

    var onInterruption: (() -> Void)?

    private var recorder: AVAudioRecorder?
    /// Whether the file is from this recorder. Another one must not delete it.
    private var hasFile = false
    private var interruptions: (any NSObjectProtocol)?

    /// From an app that was closed in the middle of a recording. Call it at launch.
    static func removeLeftover() {
        try? FileManager.default.removeItem(at: file)
    }

    func askForMicrophone() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start() throws {
        discard()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record)
            try session.setActive(true)
            let new = try AVAudioRecorder(url: Self.file, settings: Self.settings)
            guard new.record() else { throw Failure.microphoneInUse }
            recorder = new
            hasFile = true
        } catch {
            giveBackMicrophone()
            Self.removeLeftover()
            throw Failure.microphoneInUse
        }
        listenForInterruptions()
    }

    func stop() -> URL? {
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        giveBackMicrophone()
        // The recorder makes a file also when there is nothing in it.
        guard let sound = try? AVAudioFile(forReading: Self.file),
              Double(sound.length) / sound.fileFormat.sampleRate >= Self.shortest
        else {
            Self.removeLeftover()
            return nil
        }
        return Self.file
    }

    func discard() {
        guard recorder != nil || hasFile else { return }
        _ = stop()
        hasFile = false
        Self.removeLeftover()
    }

    private func listenForInterruptions() {
        interruptions = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
            MainActor.assumeIsolated { self?.onInterruption?() }
        }
    }

    /// Music from another app goes on after this.
    private func giveBackMicrophone() {
        if let interruptions { NotificationCenter.default.removeObserver(interruptions) }
        interruptions = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
