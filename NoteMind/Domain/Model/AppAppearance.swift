//
//  AppAppearance.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// The user's appearance preference. Deliberately free of SwiftUI so the domain
/// layer stays UI-framework agnostic — the mapping to `ColorScheme` lives in the
/// design system (`AppAppearance+UI.swift`).
enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}
