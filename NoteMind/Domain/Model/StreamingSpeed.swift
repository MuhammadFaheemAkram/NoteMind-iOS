//
//  StreamingSpeed.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// How fast the assistant's answer types itself out.
///
/// This exists only because the engine is local and already knows its whole answer — a
/// networked model's pace would be set by the network. It is a demo control, and the
/// Settings screen says so.
enum StreamingSpeed: String, CaseIterable, Identifiable, Sendable {
    case slow
    case natural
    case fast
    case instant

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slow: "Slow"
        case .natural: "Natural"
        case .fast: "Fast"
        case .instant: "Instant"
        }
    }

    /// Pause between emitted chunks.
    var chunkDelay: Duration {
        switch self {
        case .slow: .milliseconds(70)
        case .natural: .milliseconds(28)
        case .fast: .milliseconds(10)
        case .instant: .zero
        }
    }
}
