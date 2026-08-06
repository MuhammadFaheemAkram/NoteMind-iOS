//
//  StoreChangeBroadcaster.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// A single "the store changed" signal shared by every repository.
///
/// Two repositories now write to the same `ModelContext`, and their data is linked:
/// deleting a note cascades to its summary and tasks. Without a shared signal, deleting a
/// note through `NoteRepository` would leave `AIRepository`'s observers publishing rows
/// that no longer exist. Each repository listens, re-reads its own slice of the store, and
/// republishes.
///
/// Deliberately coarse: any write wakes every listener. For a local note library the
/// re-read costs microseconds, and precision here would buy nothing but bookkeeping.
@MainActor
final class StoreChangeBroadcaster {

    private var listeners: [UUID: () -> Void] = [:]

    /// - Returns: a token the caller passes to `unsubscribe(_:)`.
    @discardableResult
    func subscribe(_ listener: @escaping () -> Void) -> UUID {
        let token = UUID()
        listeners[token] = listener
        return token
    }

    func unsubscribe(_ token: UUID) {
        listeners[token] = nil
    }

    func storeDidChange() {
        for listener in listeners.values {
            listener()
        }
    }
}
