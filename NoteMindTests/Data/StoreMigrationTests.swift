//
//  StoreMigrationTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import SwiftData
import Testing

@testable import NoteMind

/// The models as version 1.0 had them. SwiftData knows an entity by the name of its class, so
/// these write a store that looks like one from the old app.
private enum Version1 {

    @Model final class NoteEntity {
        var id: UUID
        var title: String
        var noteBody: String
        var createdAt: Date
        var updatedAt: Date
        @Relationship(inverse: \TagEntity.notes) var tags: [TagEntity] = []
        @Relationship(deleteRule: .cascade, inverse: \NoteSummaryEntity.note) var summary: NoteSummaryEntity?
        @Relationship(deleteRule: .cascade, inverse: \GeneratedTaskEntity.note) var generatedTasks: [GeneratedTaskEntity] = []
        @Relationship(deleteRule: .cascade, inverse: \ChatTurnEntity.note) var chatTurns: [ChatTurnEntity] = []

        init(id: UUID, title: String, noteBody: String, date: Date) {
            self.id = id
            self.title = title
            self.noteBody = noteBody
            self.createdAt = date
            self.updatedAt = date
        }
    }

    @Model final class TagEntity {
        var id = UUID()
        var name = ""
        var colorHex = ""
        var notes: [NoteEntity] = []
        init() {}
    }

    @Model final class NoteSummaryEntity {
        var points: [String]
        var generatedAt: Date
        var note: NoteEntity?
        init(points: [String], generatedAt: Date) {
            self.points = points
            self.generatedAt = generatedAt
        }
    }

    @Model final class GeneratedTaskEntity {
        var id = UUID()
        var text: String
        var isDone: Bool
        var createdAt: Date
        var orderIndex = 0
        var note: NoteEntity?
        init(text: String, isDone: Bool, createdAt: Date) {
            self.text = text
            self.isDone = isDone
            self.createdAt = createdAt
        }
    }

    @Model final class ChatTurnEntity {
        var id = UUID()
        var roleRaw: String
        var text: String
        var createdAt: Date
        var orderIndex: Int
        var note: NoteEntity?
        init(roleRaw: String, text: String, createdAt: Date, orderIndex: Int) {
            self.roleRaw = roleRaw
            self.text = text
            self.createdAt = createdAt
            self.orderIndex = orderIndex
        }
    }

    static let schema = Schema([
        NoteEntity.self, TagEntity.self, NoteSummaryEntity.self, GeneratedTaskEntity.self, ChatTurnEntity.self
    ])
}

@MainActor
@Suite(.serialized)
struct StoreMigrationTests {

    @Test("A store from version 1.0 opens with everything in it")
    func opensOldStore() async throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            for end in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(atPath: url.path() + end)
            }
        }
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_770_000_000)
        try writeOldStore(at: url, noteID: id, date: date)

        let container = try ModelContainer(
            for: PersistenceController.schema,
            configurations: [ModelConfiguration(schema: PersistenceController.schema, url: url)]
        )
        let broadcaster = StoreChangeBroadcaster()
        let notes = SwiftDataNoteRepository(container: container, broadcaster: broadcaster)
        let ai = SwiftDataAIRepository(container: container, service: FakeAIService(), broadcaster: broadcaster)

        #expect(try notes.note(id: id)?.title == "Old note")
        #expect(try notes.note(id: id)?.transcript == nil)
        // Not in an account yet, so the first login takes it along.
        #expect(try notes.accountNotes(onlyUnsaved: true).map(\.id) == [id.uuidString.lowercased()])
        let history = try ai.chatHistory(noteID: id)
        #expect(history.map(\.text) == ["When?", "Friday."])
        #expect(history.allSatisfy { $0.source == .onDevice })

        let summary = StreamProbe(ai.observeSummary(noteID: id))
        let tasks = StreamProbe(ai.observeTasks(noteID: id))
        defer { summary.stop(); tasks.stop() }
        #expect(await summary.waitFor(count: 1)??.source == .onDevice)
        let old = try #require(await tasks.waitFor(count: 1)?.first)
        #expect(old.isDone)
        #expect(old.dueLabel == nil)

        // The real AI finds the old task again: the same one, still ticked, and now with a day.
        let ship = FoundTask(text: "Ship it", quote: "Ship on Friday", dueText: "on Friday", dueDay: "2027-03-05")
        let note = try #require(try notes.note(id: id))
        let found = try await SwiftDataAIRepository(
            container: container, service: ScriptedAIService(tasks: [ship]), broadcaster: broadcaster
        ).extractTasks(from: note, engine: .server).tasks
        #expect(found.map(\.id) == [old.id])
        #expect(found.first?.isDone == true)
        #expect(found.first?.dueDay == "2027-03-05")
    }

    private func writeOldStore(at url: URL, noteID: UUID, date: Date) throws {
        let container = try ModelContainer(
            for: Version1.schema,
            configurations: [ModelConfiguration(schema: Version1.schema, url: url)]
        )
        let context = container.mainContext
        let note = Version1.NoteEntity(id: noteID, title: "Old note", noteBody: "Ship on Friday.", date: date)
        context.insert(note)
        let summary = Version1.NoteSummaryEntity(points: ["Ship on Friday."], generatedAt: date)
        context.insert(summary)
        summary.note = note
        let task = Version1.GeneratedTaskEntity(text: "Ship", isDone: true, createdAt: date)
        context.insert(task)
        task.note = note
        for (index, turn) in [("user", "When?"), ("assistant", "Friday.")].enumerated() {
            let entity = Version1.ChatTurnEntity(roleRaw: turn.0, text: turn.1, createdAt: date, orderIndex: index)
            context.insert(entity)
            entity.note = note
        }
        try context.save()
    }
}
