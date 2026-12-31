//
//  Route.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Every push-navigation destination in the app. Values are `Hashable` ids rather
/// than model objects so a route stays valid across reloads and can be restored.
enum Route: Hashable, Sendable {
    case noteDetail(noteID: UUID)
    /// `nil` means "compose a new note".
    case noteEditor(noteID: UUID?)
    case tagManager
    case voiceNote
}

/// Sheets are modelled separately from `Route` because they are presented, not pushed.
enum SheetRoute: Hashable, Identifiable, Sendable {
    case askNote(noteID: UUID)

    var id: Self { self }
}

/// The three tab roots. Detail screens are never tab roots (conventions §3.6).
enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case notes
    case tasks
    case ask
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notes: "Notes"
        case .tasks: "Tasks"
        case .ask: "Ask"
        case .settings: "Settings"
        }
    }

    var symbolName: String {
        switch self {
        case .notes: "note.text"
        case .tasks: "checklist"
        case .ask: "text.magnifyingglass"
        case .settings: "gearshape"
        }
    }
}
