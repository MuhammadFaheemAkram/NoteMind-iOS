//
//  VoiceNote.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import Foundation

/// A note that the AI made from a recording. Nothing is saved before the user has seen it.
struct VoiceNote: Sendable, Equatable {
    let title: String
    let body: String
    /// What was said, word for word. It can be in Urdu, Hindi and Latin letters.
    let transcript: String
}

/// Nobody speaks in the recording, so sending it again doesn't help.
struct NoSpeechError: LocalizedError, Equatable {
    var errorDescription: String? { "Nobody could be heard. Record again, closer to the microphone." }
}
