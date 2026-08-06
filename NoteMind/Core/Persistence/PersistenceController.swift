//
//  PersistenceController.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// Builds the app's `ModelContainer`. One place owns the schema, so adding
/// `TaskItemEntity` and `ChatTurnEntity` in later phases is a one-line change here.
enum PersistenceController {

    /// Every `@Model` type the app persists.
    static var schema: Schema {
        Schema([
            NoteEntity.self,
            TagEntity.self,
            NoteSummaryEntity.self,
            GeneratedTaskEntity.self,
            ChatTurnEntity.self
        ])
    }

    /// - Parameter inMemory: `true` gives a throwaway store — used by tests and previews
    ///   so they never read or write the real database.
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
