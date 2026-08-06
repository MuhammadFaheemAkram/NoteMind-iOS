//
//  NoteCard.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// One row in the notes list: title, snippet, tag chips and how recently it changed.
struct NoteCard: View {
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(note.displayTitle)
                .font(Theme.Typography.cardTitle)
                .foregroundStyle(Theme.Palette.primaryText)
                .lineLimit(1)

            if !note.body.isBlank {
                Text(note.body.snippet())
                    .font(Theme.Typography.snippet)
                    .foregroundStyle(Theme.Palette.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: Theme.Spacing.sm) {
                if !note.tags.isEmpty {
                    // Two chips keep the row height predictable; the rest become "+n".
                    ForEach(note.tags.prefix(2)) { tag in
                        TagChip(name: tag.name, colorHex: tag.colorHex)
                    }
                    if note.tags.count > 2 {
                        Text("+\(note.tags.count - 2)")
                            .font(Theme.Typography.chip)
                            .foregroundStyle(Theme.Palette.secondaryText)
                    }
                }
                Spacer(minLength: Theme.Spacing.sm)
                Text(note.updatedAt.relativeDescription())
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Palette.secondaryText)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let now = Date()
    return VStack(spacing: Theme.Spacing.md) {
        NoteCard(note: Note(
            title: "Sprint planning",
            body: "We agreed to ship the editor this week.\nTODO: write the migration note.",
            tags: [
                Tag(name: "Work", colorHex: "#5B6CF0"),
                Tag(name: "Ideas", colorHex: "#2FB673"),
                Tag(name: "Later", colorHex: "#E4A11B")
            ],
            createdAt: now,
            updatedAt: now.addingTimeInterval(-3600)
        ))
        NoteCard(note: Note(title: "", body: "", createdAt: now, updatedAt: now))
    }
    .padding()
    .background(Theme.Palette.background)
}
