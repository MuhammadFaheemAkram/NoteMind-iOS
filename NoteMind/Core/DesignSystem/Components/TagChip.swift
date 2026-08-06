//
//  TagChip.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// A coloured pill for a tag. Doubles as a filter control (`isSelected`) and as an
/// editable chip (`onRemove`), so notes list and editor share one look.
struct TagChip: View {
    let name: String
    var colorHex: String = Theme.Palette.tagSwatches[0]
    var isSelected: Bool = false
    var onRemove: (() -> Void)?

    private var tint: Color { Color(hex: colorHex) }

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(name)
                .font(Theme.Typography.chip)
                .lineLimit(1)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(Theme.Typography.caption)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove tag \(name)")
            }
        }
        .foregroundStyle(isSelected ? Color.white : Theme.Palette.primaryText)
        .padding(.vertical, Theme.Spacing.xs + 1)
        .padding(.horizontal, Theme.Spacing.sm + 2)
        .background(
            Capsule().fill(isSelected ? tint : tint.opacity(0.14))
        )
        .overlay(
            Capsule().strokeBorder(tint.opacity(isSelected ? 0 : 0.35), lineWidth: 1)
        )
        .animation(Theme.Motion.standard, value: isSelected)
    }
}

#Preview {
    HStack {
        TagChip(name: "Work", colorHex: "#5B6CF0")
        TagChip(name: "Ideas", colorHex: "#2FB673", isSelected: true)
        TagChip(name: "Personal", colorHex: "#E4A11B", onRemove: {})
    }
    .padding()
}
