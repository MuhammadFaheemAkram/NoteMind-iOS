//
//  AIMapper.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

enum SummaryMapper {

    /// Returns `nil` for an orphaned row — a summary with no owning note can't be addressed
    /// by the domain, which keys everything on `noteID`.
    static func toDomain(_ entity: NoteSummaryEntity) -> NoteSummary? {
        guard let noteID = entity.note?.id else { return nil }
        return NoteSummary(
            noteID: noteID,
            points: entity.points,
            generatedAt: entity.generatedAt,
            source: AnswerSource(engineRaw: entity.engineRaw)
        )
    }
}

enum GeneratedTaskMapper {

    static func toDomain(_ entity: GeneratedTaskEntity) -> GeneratedTask? {
        guard let noteID = entity.note?.id else { return nil }
        return GeneratedTask(
            id: entity.id,
            noteID: noteID,
            text: entity.text,
            isDone: entity.isDone,
            createdAt: entity.createdAt,
            dueText: entity.dueText,
            dueDay: entity.dueDay
        )
    }
}

enum ChatMessageMapper {

    /// Skips rows whose note is gone or whose role this version doesn't recognise, rather
    /// than failing the whole conversation over one bad turn.
    static func toDomain(_ entity: ChatTurnEntity) -> ChatMessage? {
        guard
            let noteID = entity.note?.id,
            let role = ChatMessage.Role(rawValue: entity.roleRaw)
        else { return nil }

        return ChatMessage(
            id: entity.id,
            noteID: noteID,
            role: role,
            text: entity.text,
            createdAt: entity.createdAt,
            source: AnswerSource(engineRaw: entity.engineRaw)
        )
    }
}

private extension AnswerSource {

    /// Everything from before the real AI was answered on the device.
    init(engineRaw: String?) {
        self.init(engine: engineRaw.flatMap(AIEngine.init(rawValue:)) ?? .onDevice)
    }
}
