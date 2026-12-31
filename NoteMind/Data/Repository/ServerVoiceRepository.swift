//
//  ServerVoiceRepository.swift
//  NoteMind
//
//  Created by BitFuse on 31/12/2026.
//

import Foundation

struct ServerVoiceRepository: VoiceRepository {

    let api: NoteMindAPI

    func write(recording: URL) async throws -> VoiceNote {
        do {
            // At most 0.8 MB, so it can be in memory.
            let data = try await api.sendFile("api/v1/voice", Data(contentsOf: recording), type: "audio/m4a")
            guard let note = try? ServerJSON.decode(VoiceNoteDTO.self, from: data) else {
                throw ServerError(message: "The server could not answer. Try again.")
            }
            return VoiceNote(title: note.title, body: note.content, transcript: note.transcript)
        } catch let error as ServerError {
            switch error.code {
            case ServerError.noSpeech:
                throw NoSpeechError()
            case ServerError.notFound:
                // The address itself is unknown: a server from before voice notes.
                throw ServerError(message: "This server can't write voice notes yet.", code: error.code)
            default:
                throw error.withWords("Your recording is still here.")
            }
        }
    }
}
