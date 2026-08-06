//
//  Theme.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Design tokens for NoteMind. Views reference these instead of hardcoding
/// numbers or colours, so spacing and palette changes happen in one place.
enum Theme {

    // MARK: - Spacing

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    // MARK: - Corner radius

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 18
        static let pill: CGFloat = 999
    }

    // MARK: - Colour

    /// Built from system colours so light/dark and increased-contrast come for free.
    enum Palette {
        static let accent = Color.accentColor
        /// Distinct tint reserved for AI affordances (summarize, ask, extract).
        static let ai = Color(red: 0.42, green: 0.35, blue: 0.90)
        static let background = Color(.systemGroupedBackground)
        static let surface = Color(.secondarySystemGroupedBackground)
        static let elevatedSurface = Color(.tertiarySystemGroupedBackground)
        static let primaryText = Color.primary
        static let secondaryText = Color.secondary
        static let separator = Color(.separator)
        static let destructive = Color.red

        /// Default colours offered when creating a tag.
        static let tagSwatches: [String] = [
            "#5B6CF0", "#2FB673", "#E4A11B", "#E0574F",
            "#8E5BF0", "#00A5B5", "#D9538F", "#6B7280"
        ]
    }

    // MARK: - Typography

    /// Semantic text styles; all relative to system styles so Dynamic Type scales them.
    enum Typography {
        static let screenTitle = Font.largeTitle.weight(.bold)
        static let sectionTitle = Font.headline
        static let cardTitle = Font.headline
        static let body = Font.body
        static let snippet = Font.subheadline
        static let caption = Font.caption
        static let chip = Font.caption.weight(.medium)
    }

    // MARK: - Animation

    enum Motion {
        static let standard = Animation.easeInOut(duration: 0.22)
        /// Used while AI output streams in, so each chunk lands softly.
        static let streaming = Animation.easeOut(duration: 0.12)
    }
}
