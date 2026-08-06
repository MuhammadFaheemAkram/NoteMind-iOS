//
//  Clock.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Injected time source. Every `createdAt` / `updatedAt` in the app goes through
/// this so tests can pin "now" instead of racing the wall clock.
///
/// Named `AppClock` rather than `Clock` to avoid shadowing the standard library's
/// `Clock` protocol used by `Task.sleep`.
protocol AppClock: Sendable {
    var now: Date { get }
}

struct SystemClock: AppClock {
    var now: Date { Date() }
}
