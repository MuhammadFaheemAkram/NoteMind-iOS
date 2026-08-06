//
//  Color+Hex.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

extension Color {
    /// Tags persist their colour as a hex string, so the UI needs a way back to `Color`.
    /// Falls back to the accent colour rather than throwing — a bad swatch should
    /// never take a screen down.
    init(hex: String) {
        let cleaned = hex.trimmed.hasPrefix("#") ? String(hex.trimmed.dropFirst()) : hex.trimmed
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            self = .accentColor
            return
        }
        self.init(
            red: Double((value & 0xFF0000) >> 16) / 255,
            green: Double((value & 0x00FF00) >> 8) / 255,
            blue: Double(value & 0x0000FF) / 255
        )
    }
}
