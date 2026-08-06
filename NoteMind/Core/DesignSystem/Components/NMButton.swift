//
//  NMButton.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// The app's single button component. Keeping every call site on one type means
/// AI actions, destructive actions and plain actions stay visually consistent.
struct NMButton: View {

    enum Style {
        case primary
        case secondary
        /// Tinted with the AI accent — reserved for Summarize / Extract / Ask.
        case ai
        case destructive
    }

    let title: String
    var systemImage: String?
    var style: Style = .primary
    var isLoading: Bool = false
    var fillsWidth: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.sm) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(foreground)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .padding(.vertical, Theme.Spacing.md)
            .padding(.horizontal, Theme.Spacing.lg)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                    .strokeBorder(border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .animation(Theme.Motion.standard, value: isLoading)
    }

    private var foreground: Color {
        switch style {
        case .primary: .white
        case .secondary: Theme.Palette.primaryText
        case .ai: .white
        case .destructive: Theme.Palette.destructive
        }
    }

    private var background: Color {
        switch style {
        case .primary: Theme.Palette.accent
        case .secondary: Theme.Palette.elevatedSurface
        case .ai: Theme.Palette.ai
        case .destructive: Theme.Palette.destructive.opacity(0.12)
        }
    }

    private var border: Color {
        switch style {
        case .primary, .ai: .clear
        case .secondary: Theme.Palette.separator.opacity(0.6)
        case .destructive: Theme.Palette.destructive.opacity(0.25)
        }
    }
}

#Preview {
    VStack(spacing: Theme.Spacing.md) {
        NMButton(title: "Save", systemImage: "checkmark", style: .primary) {}
        NMButton(title: "Cancel", style: .secondary) {}
        NMButton(title: "Summarize", systemImage: "sparkles", style: .ai) {}
        NMButton(title: "Working", style: .ai, isLoading: true) {}
        NMButton(title: "Delete", systemImage: "trash", style: .destructive, fillsWidth: true) {}
    }
    .padding()
}
