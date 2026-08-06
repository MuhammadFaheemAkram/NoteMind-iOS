//
//  AppError.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// A single error type the whole app surfaces to the UI, so views never have to
/// reason about which layer an error came from (SwiftData, the AI engine, …).
enum AppError: LocalizedError, Equatable, Sendable {
    case notFound
    case persistence(String)
    case ai(String)
    case cancelled
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            "We couldn't find what you were looking for."
        case .persistence(let detail):
            "Something went wrong saving your data. \(detail)"
        case .ai(let detail):
            "The assistant couldn't finish that. \(detail)"
        case .cancelled:
            "That was cancelled."
        case .unknown(let detail):
            detail
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .notFound: "It may have been deleted. Try going back."
        case .persistence: "Try again in a moment."
        case .ai: "Try running it again."
        case .cancelled: nil
        case .unknown: "Try again."
        }
    }
}
