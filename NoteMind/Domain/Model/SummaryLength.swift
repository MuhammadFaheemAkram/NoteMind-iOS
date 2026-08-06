//
//  SummaryLength.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// How many key points Summarize should aim for. Stored as a preference and passed into
/// the AI engine per run, so the engine itself stays stateless.
enum SummaryLength: String, CaseIterable, Identifiable, Sendable {
    case brief
    case standard
    case detailed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brief: "Brief"
        case .standard: "Standard"
        case .detailed: "Detailed"
        }
    }

    /// Upper bound on key points. A short note may legitimately produce fewer.
    var maxPoints: Int {
        switch self {
        case .brief: 3
        case .standard: 4
        case .detailed: 6
        }
    }
}
