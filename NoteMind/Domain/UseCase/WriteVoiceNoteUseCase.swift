//
//  WriteVoiceNoteUseCase.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import Foundation

struct WriteVoiceNoteUseCase: Sendable {
    private let repository: any VoiceRepository

    init(repository: any VoiceRepository) {
        self.repository = repository
    }

    func callAsFunction(recording: URL) async throws -> VoiceNote {
        try await repository.write(recording: recording)
    }
}
