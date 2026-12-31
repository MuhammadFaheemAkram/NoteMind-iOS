//
//  NoteRepository.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The domain's view of storage. Nothing above this protocol knows that SwiftData
/// exists — swapping in Core Data, a file store, or an in-memory fake means writing
/// one new conformance and changing one line in `AppEnvironment`.
///
/// Isolated to the main actor because the implementation drives SwiftData's
/// `mainContext`; see `SwiftDataNoteRepository` for why that is the right trade-off
/// for a local-first app of this size.
@MainActor
protocol NoteRepository {

    /// Emits the full note list, newest first, and re-emits after every mutation.
    /// The stream never finishes on its own — it ends when the consuming task is
    /// cancelled.
    func observeNotes() -> AsyncStream<[Note]>

    /// Emits every tag in the library, alphabetically, re-emitting after mutations.
    func observeTags() -> AsyncStream<[Tag]>

    func note(id: UUID) throws -> Note?

    // With an account, these three go to the server first, and throw when it can't be reached.
    // Then nothing has changed on the device either.

    /// - Parameters:
    ///   - id: chosen by the caller, and the same again after a failure. The server may have the
    ///     note although its answer got lost, and with a new id there would be two.
    ///   - transcript: the original words of a spoken note. An edit keeps them.
    @discardableResult
    func createNote(
        id: UUID, title: String, body: String, tagIDs: [UUID], transcript: String?
    ) async throws -> Note

    func updateNote(id: UUID, title: String, body: String, tagIDs: [UUID]) async throws

    func deleteNote(id: UUID) async throws

    /// Returns the existing tag when one already matches `name` case-insensitively,
    /// so the same tag is never created twice.
    @discardableResult
    func addTag(name: String, colorHex: String) throws -> Tag

    /// Renames and/or recolours a tag. Throws if another tag already owns the name.
    func updateTag(id: UUID, name: String, colorHex: String) throws

    /// Removes the tag from the library and detaches it from every note. The notes
    /// themselves are untouched.
    func deleteTag(id: UUID) throws
}
