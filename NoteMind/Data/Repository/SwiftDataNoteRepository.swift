//
//  SwiftDataNoteRepository.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// SwiftData-backed `NoteRepository`.
///
/// **Why `@MainActor`.** It drives `ModelContainer.mainContext`. `ModelContext` is
/// not `Sendable` and is bound to the actor that created it, so pinning the whole
/// repository to the main actor is what makes the Swift 6 checker happy without
/// scattering `nonisolated(unsafe)` around. For a local-first library of notes the
/// reads are trivially fast; the moment something expensive appears (bulk import,
/// full-text indexing) the answer is a `@ModelActor` background actor behind this
/// same protocol, not a change anywhere above it.
///
/// **Why hand-rolled streams.** The UI must react to writes, but views are not
/// allowed to `@Query` the store directly (conventions §3.3). Since every mutation
/// already funnels through this type, it can re-fetch and broadcast to its own
/// `AsyncStream` continuations — one reactive source of truth, no `@Query` leaking
/// into the view layer.
@MainActor
final class SwiftDataNoteRepository: NoteRepository {

    /// Held so the container outlives the repository. `mainContext` is owned by the
    /// container, so keeping only the context leaves it dangling the moment the caller
    /// releases the container — which crashes on the first fetch or insert.
    private let container: ModelContainer
    private let context: ModelContext
    private let clock: any AppClock
    private let broadcaster: StoreChangeBroadcaster

    private var noteObservers: [UUID: AsyncStream<[Note]>.Continuation] = [:]
    private var tagObservers: [UUID: AsyncStream<[Tag]>.Continuation] = [:]

    private var broadcastToken: UUID?

    init(
        container: ModelContainer,
        broadcaster: StoreChangeBroadcaster,
        clock: any AppClock = SystemClock()
    ) {
        self.container = container
        self.context = container.mainContext
        self.broadcaster = broadcaster
        self.clock = clock

        self.broadcastToken = broadcaster.subscribe { [weak self] in
            self?.publish()
        }
    }

    deinit {
        // `deinit` is nonisolated, so capture the main-actor state rather than reading
        // `self` inside the hop.
        if let token = broadcastToken {
            let broadcaster = broadcaster
            Task { @MainActor in broadcaster.unsubscribe(token) }
        }
    }

    // MARK: - Observation

    func observeNotes() -> AsyncStream<[Note]> {
        AsyncStream { continuation in
            let token = UUID()
            noteObservers[token] = continuation
            continuation.yield((try? fetchNotes()) ?? [])
            continuation.onTermination = { [weak self] _ in
                // `onTermination` is called from whichever context cancelled the
                // consumer, so hop back to the main actor before mutating state.
                Task { @MainActor [weak self] in
                    self?.noteObservers[token] = nil
                }
            }
        }
    }

    func observeTags() -> AsyncStream<[Tag]> {
        AsyncStream { continuation in
            let token = UUID()
            tagObservers[token] = continuation
            continuation.yield((try? fetchTags()) ?? [])
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.tagObservers[token] = nil
                }
            }
        }
    }

    // MARK: - Notes

    func note(id: UUID) throws -> Note? {
        try noteEntity(id: id).map(NoteMapper.toDomain)
    }

    @discardableResult
    func createNote(
        id: UUID = UUID(), title: String, body: String, tagIDs: [UUID], transcript: String? = nil
    ) throws -> Note {
        try createNote(
            id: id, title: title, body: body, tagIDs: tagIDs, transcript: transcript, at: clock.now, serverID: nil
        )
    }

    @discardableResult
    func createNote(
        id: UUID,
        title: String,
        body: String,
        tagIDs: [UUID],
        transcript: String?,
        at date: Date,
        serverID: String?
    ) throws -> Note {
        let entity = NoteEntity(
            id: id,
            title: title.trimmed,
            noteBody: body,
            createdAt: date,
            updatedAt: date,
            serverID: serverID,
            transcript: transcript,
            tags: try tagEntities(ids: tagIDs)
        )
        context.insert(entity)
        try save()
        broadcaster.storeDidChange()
        return NoteMapper.toDomain(entity)
    }

    func updateNote(id: UUID, title: String, body: String, tagIDs: [UUID]) throws {
        try updateNote(id: id, title: title, body: body, tagIDs: tagIDs, at: clock.now, serverID: nil)
    }

    /// - Parameter serverID: set when the server has this note now.
    func updateNote(
        id: UUID, title: String, body: String, tagIDs: [UUID], at date: Date, serverID: String?
    ) throws {
        guard let entity = try noteEntity(id: id) else { throw AppError.notFound }
        entity.title = title.trimmed
        entity.noteBody = body
        entity.tags = try tagEntities(ids: tagIDs)
        entity.updatedAt = date
        if let serverID { entity.serverID = serverID }
        try save()
        broadcaster.storeDidChange()
    }

    func deleteNote(id: UUID) throws {
        guard let entity = try noteEntity(id: id) else { throw AppError.notFound }
        context.delete(entity)
        try save()
        broadcaster.storeDidChange()
    }

    // MARK: - The copy of the account

    /// Nothing that could belong to somebody.
    func isEmpty() throws -> Bool {
        try fetch(FetchDescriptor<NoteEntity>()).isEmpty && fetch(FetchDescriptor<TagEntity>()).isEmpty
    }

    func accountNote(id: UUID) throws -> AccountNote? {
        try noteEntity(id: id).map(Self.accountNote)
    }

    /// - Parameter onlyUnsaved: without the ones that are in the account already.
    func accountNotes(onlyUnsaved: Bool) throws -> [AccountNote] {
        try fetch(FetchDescriptor<NoteEntity>())
            .filter { !onlyUnsaved || $0.serverID == nil }
            .map(Self.accountNote)
    }

    /// Which note on this device the server means. `nil` for a note that came later, from
    /// another phone.
    func noteID(ofServerID serverID: String) throws -> UUID? {
        try fetch(FetchDescriptor<NoteEntity>(predicate: #Predicate { $0.serverID == serverID })).first?.id
    }

    /// Makes the device the same as the account. A note that is already here keeps its tags,
    /// tasks, summary and conversation.
    func replaceNotes(with notes: [AccountNote]) throws {
        var old: [String: NoteEntity] = [:]
        for entity in try fetch(FetchDescriptor<NoteEntity>()) { old[Self.serverID(of: entity)] = entity }

        for note in notes {
            if let entity = old.removeValue(forKey: note.id) {
                entity.title = note.title
                entity.noteBody = note.body
                entity.createdAt = note.createdAt
                entity.updatedAt = note.updatedAt
                entity.serverID = note.id
                entity.transcript = note.transcript
            } else {
                context.insert(NoteEntity(
                    id: UUID(uuidString: note.id) ?? UUID(),
                    title: note.title,
                    noteBody: note.body,
                    createdAt: note.createdAt,
                    updatedAt: note.updatedAt,
                    serverID: note.id,
                    transcript: note.transcript
                ))
            }
        }
        // Gone from the account, so deleted on another phone. A note that never got there is
        // only here, and stays.
        for entity in old.values where entity.serverID != nil { context.delete(entity) }
        try save()
        broadcaster.storeDidChange()
    }

    /// Everything goes: the notes with all that hangs on them, and the tags.
    func removeEverything() throws {
        for note in try fetch(FetchDescriptor<NoteEntity>()) { context.delete(note) }
        for tag in try fetch(FetchDescriptor<TagEntity>()) { context.delete(tag) }
        try save()
        broadcaster.storeDidChange()
    }

    /// The id that a note has, or will have, in the account. In small letters, like Android's.
    static func newServerID(for id: UUID) -> String { id.uuidString.lowercased() }

    private static func serverID(of entity: NoteEntity) -> String {
        entity.serverID ?? newServerID(for: entity.id)
    }

    private static func accountNote(_ entity: NoteEntity) -> AccountNote {
        AccountNote(
            id: serverID(of: entity),
            title: entity.title,
            body: entity.noteBody,
            createdAt: entity.createdAt,
            updatedAt: entity.updatedAt,
            transcript: entity.transcript
        )
    }

    // MARK: - Tags

    @discardableResult
    func addTag(name: String, colorHex: String) throws -> Tag {
        let cleanedName = name.trimmed
        guard !cleanedName.isEmpty else { throw AppError.persistence("A tag needs a name.") }

        if let existing = try tagEntity(named: cleanedName) {
            return TagMapper.toDomain(existing)
        }

        let entity = TagEntity(name: cleanedName, colorHex: colorHex)
        context.insert(entity)
        try save()
        broadcaster.storeDidChange()
        return TagMapper.toDomain(entity)
    }

    func updateTag(id: UUID, name: String, colorHex: String) throws {
        let cleanedName = name.trimmed
        guard !cleanedName.isEmpty else { throw AppError.persistence("A tag needs a name.") }
        guard let entity = try tagEntity(id: id) else { throw AppError.notFound }

        // Renaming onto another tag's name would create the duplicate `addTag` exists to
        // prevent, so it's rejected rather than silently merged.
        if let clash = try tagEntity(named: cleanedName), clash.id != id {
            throw AppError.persistence("There's already a tag called \"\(clash.name)\".")
        }

        entity.name = cleanedName
        entity.colorHex = colorHex
        try save()
        broadcaster.storeDidChange()
    }

    func deleteTag(id: UUID) throws {
        guard let entity = try tagEntity(id: id) else { throw AppError.notFound }
        // The relationship nullifies rather than cascades, so notes keep their content and
        // simply lose the label.
        context.delete(entity)
        try save()
        broadcaster.storeDidChange()
    }

    // MARK: - Fetching

    private func fetchNotes() throws -> [Note] {
        let descriptor = FetchDescriptor<NoteEntity>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        return try fetch(descriptor).map(NoteMapper.toDomain)
    }

    private func fetchTags() throws -> [Tag] {
        let descriptor = FetchDescriptor<TagEntity>(
            sortBy: [SortDescriptor(\.name, comparator: .localizedStandard)]
        )
        return try fetch(descriptor).map(TagMapper.toDomain)
    }

    private func noteEntity(id: UUID) throws -> NoteEntity? {
        var descriptor = FetchDescriptor<NoteEntity>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    private func tagEntities(ids: [UUID]) throws -> [TagEntity] {
        guard !ids.isEmpty else { return [] }
        let wanted = Set(ids)
        let descriptor = FetchDescriptor<TagEntity>(predicate: #Predicate { wanted.contains($0.id) })
        return try fetch(descriptor)
    }

    private func tagEntity(id: UUID) throws -> TagEntity? {
        var descriptor = FetchDescriptor<TagEntity>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    private func tagEntity(named name: String) throws -> TagEntity? {
        // Compared in Swift rather than in the predicate because SwiftData cannot
        // translate a localized case-insensitive comparison into a store query.
        //
        // Not `localizedStandardCompare`: that one applies `.forcedOrdering` to
        // guarantee a total order, so "Work" and "work" never compare `.orderedSame`.
        try fetch(FetchDescriptor<TagEntity>()).first { entity in
            entity.name.compare(
                name,
                options: [.caseInsensitive, .diacriticInsensitive],
                range: nil,
                locale: .current
            ) == .orderedSame
        }
    }

    private func fetch<T>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        do {
            return try context.fetch(descriptor)
        } catch {
            throw AppError.persistence(error.localizedDescription)
        }
    }

    // MARK: - Writing

    private func save() throws {
        do {
            try context.save()
        } catch {
            throw AppError.persistence(error.localizedDescription)
        }
    }

    /// Re-reads the store once and pushes the result to every live consumer. Called for
    /// any write in the app, not just this repository's — see `StoreChangeBroadcaster`.
    private func publish() {
        if let notes = try? fetchNotes() {
            for continuation in noteObservers.values { continuation.yield(notes) }
        }
        if let tags = try? fetchTags() {
            for continuation in tagObservers.values { continuation.yield(tags) }
        }
    }
}
