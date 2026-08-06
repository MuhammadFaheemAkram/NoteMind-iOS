//
//  AppAppearance+UI.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

extension AppAppearance {
    /// `nil` lets the system decide, which is what `.system` means.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var symbolName: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }
}
