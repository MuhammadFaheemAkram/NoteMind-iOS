//
//  TaskRow.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// One generated action item: a checkbox and its text.
struct TaskRow: View {
    let task: GeneratedTask
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.md) {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.isDone ? Theme.Palette.ai : Theme.Palette.secondaryText)
                    .imageScale(.large)
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(task.text)
                        .font(Theme.Typography.snippet)
                        .strikethrough(task.isDone, color: Theme.Palette.secondaryText)
                        .foregroundStyle(task.isDone ? Theme.Palette.secondaryText : Theme.Palette.primaryText)
                    if let due = task.dueLabel {
                        Text(due)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Palette.secondaryText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(task.isDone ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel([task.text, task.dueLabel].compactMap { $0 }.joined(separator: ". "))
        .accessibilityValue(task.isDone ? "Done" : "Not done")
        .animation(Theme.Motion.standard, value: task.isDone)
    }
}

#Preview {
    let now = Date()
    return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
        TaskRow(task: GeneratedTask(noteID: UUID(), text: "Write the migration note", createdAt: now, dueText: "Friday tak", dueDay: "2027-03-05")) {}
        TaskRow(task: GeneratedTask(noteID: UUID(), text: "Ask design about the empty state copy", isDone: true, createdAt: now)) {}
    }
    .padding()
}
