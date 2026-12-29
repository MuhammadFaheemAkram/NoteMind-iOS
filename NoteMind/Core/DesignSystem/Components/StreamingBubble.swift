//
//  StreamingBubble.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// A chat bubble. Renders both roles, and grows smoothly while an assistant answer is
/// still arriving — hence the name: the streaming case is the one it exists for.
struct StreamingBubble: View {
    let role: ChatMessage.Role
    let text: String

    /// While true, a caret blinks after the text.
    var isStreaming: Bool = false

    /// Who answered, or what is wrong with the answer. Shown under a finished one.
    var caption: String?

    private var isAssistant: Bool { role == .assistant }

    var body: some View {
        HStack {
            if !isAssistant { Spacer(minLength: Theme.Spacing.xxl) }

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Group {
                    if isStreaming {
                        // Caret and text share one Text so the caret sits on the last line
                        // rather than wrapping to its own.
                        Text(text) + Text(text.isEmpty ? "▌" : " ▌").foregroundColor(Theme.Palette.ai)
                    } else {
                        Text(text)
                    }
                }
                .font(Theme.Typography.body)
                .foregroundStyle(isAssistant ? Theme.Palette.primaryText : .white)
                .frame(maxWidth: .infinity, alignment: .leading)

                if let caption, isAssistant, !isStreaming, !text.isEmpty {
                    Text(caption)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Palette.secondaryText)
                }
            }
            .padding(.vertical, Theme.Spacing.md)
            .padding(.horizontal, Theme.Spacing.lg)
            .background(
                isAssistant ? Theme.Palette.ai.opacity(0.10) : Theme.Palette.accent,
                in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            )

            if isAssistant { Spacer(minLength: Theme.Spacing.xxl) }
        }
        .animation(Theme.Motion.streaming, value: text)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isAssistant ? "Assistant" : "You")
        .accessibilityValue([text, isStreaming ? nil : caption].compactMap { $0 }.joined(separator: ". "))
    }
}

#Preview {
    ScrollView {
        VStack(spacing: Theme.Spacing.md) {
            StreamingBubble(role: .user, text: "When does the editor ship?")
            StreamingBubble(role: .assistant, text: "We agreed to ship the editor this week.", caption: "Answered by the real AI")
            StreamingBubble(role: .assistant, text: NoteQA.notFoundMessage)
            StreamingBubble(role: .assistant, text: "We agreed to ship", isStreaming: true)
            StreamingBubble(role: .assistant, text: "", isStreaming: true)
        }
        .padding()
    }
    .background(Theme.Palette.background)
}
