//
//  AIActionBar.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// The row of assistant actions on a note. All three share one component so they read as
/// one feature rather than three unrelated buttons.
struct AIActionBar: View {

    enum Action: Hashable {
        case summarize
        case extractTasks
        case ask

        var title: String {
            switch self {
            case .summarize: "Summarize"
            case .extractTasks: "Extract Tasks"
            case .ask: "Ask"
            }
        }

        var symbolName: String {
            switch self {
            case .summarize: "text.append"
            case .extractTasks: "checklist"
            case .ask: "bubble.left.and.text.bubble.right"
            }
        }
    }

    /// Which action is mid-flight, if any. Only one runs at a time.
    var runningAction: Action?
    var disabledActions: Set<Action> = []
    let perform: (Action) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Spacing.sm) {
                ForEach([Action.summarize, .extractTasks, .ask], id: \.self) { action in
                    NMButton(
                        title: action.title,
                        systemImage: action.symbolName,
                        style: .ai,
                        isLoading: runningAction == action
                    ) {
                        perform(action)
                    }
                    // Anything running blocks the rest — two engine runs writing the same
                    // note at once would race.
                    .disabled(disabledActions.contains(action) || (runningAction != nil && runningAction != action))
                    .opacity(disabledActions.contains(action) ? 0.45 : 1)
                }
            }
            .padding(.vertical, Theme.Spacing.xxs)
        }
        .scrollIndicators(.hidden)
    }
}

#Preview {
    VStack(spacing: Theme.Spacing.lg) {
        AIActionBar { _ in }
        AIActionBar(runningAction: .summarize) { _ in }
        AIActionBar(disabledActions: [.ask]) { _ in }
    }
    .padding()
}
