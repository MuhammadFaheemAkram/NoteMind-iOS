//
//  ServerFirstNoteRepository.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// The notes of an account.
///
/// Reading is from this device, so it works without a connection. A change goes to the server
/// first, and to the device only when the server has it. So the device never has something that
/// the server doesn't, and there is nothing to merge. Tags are only on this device.
@MainActor
final class ServerFirstNoteRepository: NoteRepository {

    private let device: SwiftDataNoteRepository
    private let account: AccountNotes
    private let logins: LoginStore
    private let clock: any AppClock

    init(device: SwiftDataNoteRepository, account: AccountNotes, logins: LoginStore, clock: any AppClock) {
        self.device = device
        self.account = account
        self.logins = logins
        self.clock = clock
    }

    // MARK: - Notes

    func observeNotes() -> AsyncStream<[Note]> { device.observeNotes() }

    func note(id: UUID) throws -> Note? { try device.note(id: id) }

    @discardableResult
    func createNote(
        id: UUID, title: String, body: String, tagIDs: [UUID], transcript: String? = nil
    ) async throws -> Note {
        let now = clock.now
        let note = AccountNote(
            id: SwiftDataNoteRepository.newServerID(for: id),
            title: title.trimmed,
            body: body,
            createdAt: now,
            updatedAt: now,
            transcript: transcript
        )
        try await onServer(failed: "Not saved.") { try await $0.save(note) }
        return try device.createNote(
            id: id, title: title, body: body, tagIDs: tagIDs, transcript: transcript, at: now, serverID: note.id
        )
    }

    func updateNote(id: UUID, title: String, body: String, tagIDs: [UUID]) async throws {
        guard let old = try device.accountNote(id: id) else { throw AppError.notFound }
        let note = AccountNote(
            id: old.id,
            title: title.trimmed,
            body: body,
            createdAt: old.createdAt,
            updatedAt: clock.now,
            transcript: old.transcript
        )
        try await onServer(failed: "Not saved.") { try await $0.save(note) }
        try device.updateNote(
            id: id, title: title, body: body, tagIDs: tagIDs, at: note.updatedAt, serverID: note.id
        )
    }

    func deleteNote(id: UUID) async throws {
        guard let note = try device.accountNote(id: id) else { throw AppError.notFound }
        try await onServer(failed: "Not deleted.") { try await $0.delete(id: note.id) }
        try device.deleteNote(id: id)
    }

    /// In a task of its own: leaving the screen must not stop it between the server and the
    /// device.
    private func onServer(
        failed: String,
        _ change: @escaping @Sendable (AccountNotes) async throws -> Void
    ) async throws {
        let owner = logins.state.user
        let account = account
        do {
            try await Task { try await change(account) }.value
        } catch let error as ServerError {
            throw error.withWords(failed)
        }
        // Somebody else logged in while it was on its way: this is not their note.
        guard logins.state.user?.id == owner?.id else { throw ServerError.loginEnded }
    }

    // MARK: - Tags

    func observeTags() -> AsyncStream<[Tag]> { device.observeTags() }

    @discardableResult
    func addTag(name: String, colorHex: String) throws -> Tag {
        try device.addTag(name: name, colorHex: colorHex)
    }

    func updateTag(id: UUID, name: String, colorHex: String) throws {
        try device.updateTag(id: id, name: name, colorHex: colorHex)
    }

    func deleteTag(id: UUID) throws { try device.deleteTag(id: id) }
}
