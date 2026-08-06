//
//  SearchField.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Inline search box used above the notes list. Kept as a component rather than
/// `.searchable` so it can sit alongside the tag filter row in the same header.
struct SearchField: View {
    @Binding var text: String
    var placeholder: String = "Search"

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.Palette.secondaryText)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.vertical, Theme.Spacing.sm + 2)
        .padding(.horizontal, Theme.Spacing.md)
        .background(Theme.Palette.elevatedSurface, in: Capsule())
    }
}

#Preview {
    @Previewable @State var query = ""
    return VStack {
        SearchField(text: $query, placeholder: "Search notes")
    }
    .padding()
}
