//
//  VoiceRepository.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import Foundation

/// Only the real AI can do this. The engine on the device can't write down Urdu and English in
/// one recording.
protocol VoiceRepository: Sendable {
    /// Throws `NoSpeechError` when nobody can be heard.
    func write(recording: URL) async throws -> VoiceNote
}

/// One recording at a time, in a file that only this app can read.
@MainActor
protocol VoiceRecorder: AnyObject {

    /// Something else took the microphone away, such as a phone call. What was said before is
    /// still there: `stop()` gives it.
    var onInterruption: (() -> Void)? { get set }

    /// iOS asks the user only once. After that, this gives the same answer without a question.
    func askForMicrophone() async -> Bool

    /// Throws when the microphone can't be used now.
    func start() throws

    /// `nil` when there is no sound in it yet, such as after a very short time.
    func stop() -> URL?

    /// Stops, and deletes the recording. It is also fine when there is none.
    func discard()
}
