//
//  AccountNotes.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// A note as the server has it. It knows no tags; those stay on the device.
struct AccountNote: Sendable, Equatable {

    private static let maxTitleLength = 1_000
    private static let maxBodyLength = 100_000

    /// Any text of up to 64 characters. The apps use a UUID, but that is not promised.
    let id: String
    let title: String
    let body: String
    let createdAt: Date
    let updatedAt: Date
    /// The original words of a spoken note.
    var transcript: String?

    /// The server counts Unicode code points. `count` can be smaller.
    var isTooLong: Bool {
        title.unicodeScalars.count > Self.maxTitleLength || body.unicodeScalars.count > Self.maxBodyLength
    }
}

/// The notes on the server, which are the original.
struct AccountNotes: Sendable {

    private static let path = "api/v1/notes"

    let api: NoteMindAPI

    /// - Parameter login: only for a login that isn't saved yet.
    func all(as login: Login? = nil) async throws -> [AccountNote] {
        let data = try await api.send(.get, Self.path, as: login, timeLimit: 30)
        guard let answer = try? ServerJSON.decode(NotesDTO.self, from: data) else { throw Self.unreadable }
        return try answer.notes.map { note in
            guard let createdAt = ServerTime.date(from: note.createdAt),
                  let updatedAt = ServerTime.date(from: note.updatedAt)
            else { throw Self.unreadable }
            return AccountNote(
                id: note.localId,
                title: note.title,
                body: note.content,
                createdAt: createdAt,
                updatedAt: updatedAt,
                transcript: note.transcript
            )
        }
    }

    /// New or changed. Sending the same note twice is fine.
    func save(_ note: AccountNote, as login: Login? = nil) async throws {
        guard !note.isTooLong else { throw ServerError.noteTooLong }
        let body = NoteToSaveDTO(
            title: note.title,
            content: note.body,
            createdAt: ServerTime.string(from: note.createdAt),
            updatedAt: ServerTime.string(from: note.updatedAt),
            transcript: note.transcript
        )
        try await api.send(.put, "\(Self.path)/\(note.id)", body: body, as: login)
    }

    /// It is also fine when the note is already gone.
    func delete(id: String) async throws {
        try await api.send(.delete, "\(Self.path)/\(id)")
    }

    private static let unreadable = ServerError(message: "The server could not answer. Try again.")
}
