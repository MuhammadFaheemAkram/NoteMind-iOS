//
//  TestSupport.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

@testable import NoteMind

/// A clock whose "now" the test controls, so timestamp assertions are exact instead
/// of racing the wall clock.
final class FixedClock: AppClock, @unchecked Sendable {
    private let lock = NSLock()
    private var _now: Date

    init(now: Date = Date(timeIntervalSince1970: 1_770_000_000)) {
        self._now = now
    }

    var now: Date {
        lock.withLock { _now }
    }

    func advance(by interval: TimeInterval) {
        lock.withLock { _now += interval }
    }
}

enum TestFactory {

    /// A fresh in-memory store per test — no disk, no shared state between tests.
    @MainActor
    static func makeRepository(clock: any AppClock = FixedClock()) throws -> SwiftDataNoteRepository {
        let container = try PersistenceController.makeContainer(inMemory: true)
        return SwiftDataNoteRepository(
            container: container,
            broadcaster: StoreChangeBroadcaster(),
            clock: clock
        )
    }

    /// A note repository and an AI repository over one store, sharing one broadcaster —
    /// the same wiring `AppEnvironment` builds, so cascade-delete behaviour is covered.
    @MainActor
    static func makeAIStack(
        clock: any AppClock = FixedClock(),
        // Pacing is per-call now (`AIRunOptions`), so the default engine is already
        // instant for anything the repository drains.
        service: any AIService = FakeAIService()
    ) throws -> (notes: SwiftDataNoteRepository, ai: SwiftDataAIRepository) {
        let container = try PersistenceController.makeContainer(inMemory: true)
        let broadcaster = StoreChangeBroadcaster()
        return (
            SwiftDataNoteRepository(container: container, broadcaster: broadcaster, clock: clock),
            SwiftDataAIRepository(
                container: container,
                service: service,
                broadcaster: broadcaster,
                clock: clock
            )
        )
    }

    static func note(
        id: UUID = UUID(),
        title: String,
        body: String = "",
        tags: [Tag] = [],
        updatedAt: Date = Date(timeIntervalSince1970: 1_770_000_000)
    ) -> Note {
        Note(id: id, title: title, body: body, tags: tags, createdAt: updatedAt, updatedAt: updatedAt)
    }
}

/// Records everything an `AsyncStream` emits.
///
/// Tests could hold the stream's iterator directly, but `next()` is `mutating` and
/// awaiting it inside an `#expect(...)` macro trips Swift's exclusive-access
/// enforcement. Collecting into a reference type sidesteps that, and `waitFor`
/// gives every wait an upper bound — a stream that stops delivering fails the test
/// instead of hanging the whole suite.
@MainActor
final class StreamProbe<Element: Sendable> {

    private(set) var values: [Element] = []
    private var task: Task<Void, Never>?

    init(_ stream: AsyncStream<Element>) {
        task = Task { [weak self] in
            for await value in stream {
                self?.values.append(value)
            }
        }
    }

    var latest: Element? { values.last }

    func stop() {
        task?.cancel()
        task = nil
    }

    /// Returns the `count`-th emission once it arrives, or `nil` if it never does.
    func waitFor(count: Int) async -> Element? {
        _ = await waitUntil { [weak self] in (self?.values.count ?? 0) >= count }
        guard values.count >= count else { return nil }
        return values[count - 1]
    }
}

/// Yields the main actor until `condition` holds. Bounded, so a view model that
/// never reaches the expected state produces a failed assertion rather than a
/// suite that never finishes.
@MainActor
@discardableResult
func waitUntil(turns: Int = 1_000, _ condition: () -> Bool) async -> Bool {
    for _ in 0..<turns {
        if condition() { return true }
        await Task.yield()
    }
    return condition()
}

/// Lets pending main-actor work run when there is no specific condition to wait on.
@MainActor
func settle(turns: Int = 100) async {
    for _ in 0..<turns {
        await Task.yield()
    }
}
