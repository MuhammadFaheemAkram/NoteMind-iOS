//
//  AnswerSource.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// Who answers when the assistant is asked. The user chooses in Settings.
enum AIEngine: String, CaseIterable, Identifiable, Sendable {
    case onDevice
    /// A real language model, behind the NoteMind server.
    case server

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onDevice: "On this device"
        case .server: "Real AI"
        }
    }
}

/// Why the device answered although the user chose the real AI. Only cases where trying
/// again can't help right now; for everything else the user decides.
enum FallbackReason: Sendable, Equatable {
    case noConnection
    case noAI
    case tooLong
}

/// Who really gave an answer, which can differ from what the user chose.
struct AnswerSource: Sendable, Equatable {
    let engine: AIEngine
    var fallbackReason: FallbackReason?

    static let onDevice = AnswerSource(engine: .onDevice)
    static let server = AnswerSource(engine: .server)

    /// For the lines that say who answered. `nil` when the user got what they chose.
    var fallbackNotice: String? {
        switch fallbackReason {
        case nil: nil
        case .noConnection: "Answered on this device, because the server can't be reached."
        case .noAI: "Answered on this device, because the real AI is not available now."
        case .tooLong: "Answered on this device, because this text is too long for the real AI."
        }
    }
}
