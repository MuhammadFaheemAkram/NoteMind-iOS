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

    @discardableResult
    func createNote(title: String, body: String, tagIDs: [UUID]) throws -> Note

    func updateNote(id: UUID, title: String, body: String, tagIDs: [UUID]) throws

    func deleteNote(id: UUID) throws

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
