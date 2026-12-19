//
//  FindBar.swift
//  Zutto
//

import SwiftUI

/// The find bar along the top of a tab's terminal, in the look of the system's: a search
/// field, where the current match is among all, the two arrows and "Done".
///
/// Typing searches as you type. Return goes to the next match and Shift-Return to the
/// previous one. Escape, like "Done", closes the bar.
struct FindBar: View {
    /// The tab's search text, where the store keeps it. Typing changes it there, and it
    /// can change without typing, when the selection is taken as the search text.
    @Binding var text: String

    /// What the field says about the matches, such as "2 of 14", or `nil` for nothing.
    var summary: String?

    /// Whether there is a match to go to, which the two arrows need.
    var canNavigate = false

    /// How many times the bar was asked to take the keyboard. It takes it when it
    /// opens, and again each time the number changes.
    var focusRequests = 1

    let navigate: (SearchDirection) -> Void
    let end: () -> Void

    /// Called when the field takes the keyboard: in a split, its pane is focused.
    var tookKeyboard: () -> Void = {}

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            FindField(text: $text, summary: summary)
                .focused($isFocused)
                .onSubmit {
                    navigate(.next)
                }
                .onKeyPress(.return, phases: .down) { press in
                    guard press.modifiers.contains(.shift) else {
                        return .ignored
                    }

                    navigate(.previous)

                    return .handled
                }
                .onExitCommand(perform: end)
                .onChange(of: isFocused) { _, isFocused in
                    if isFocused {
                        tookKeyboard()
                    }
                }

            FindNavigationButtons(isEnabled: canNavigate, navigate: navigate)

            Button("Done", action: end)
        }
        .controlSize(.small)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
        .onChange(of: focusRequests, initial: true) {
            isFocused = true
        }
    }
}

#Preview("Found") {
    FindBar(
        text: .constant("error"),
        summary: SearchMatches(index: 2, total: 14).summary,
        canNavigate: true,
        navigate: { _ in },
        end: {}
    )
    .frame(width: 520)
}

#Preview("Not found") {
    FindBar(
        text: .constant("zebra"),
        summary: SearchMatches(index: 0, total: 0).summary,
        canNavigate: true,
        navigate: { _ in },
        end: {}
    )
    .frame(width: 520)
}

#Preview("Empty") {
    FindBar(text: .constant(""), navigate: { _ in }, end: {})
        .frame(width: 520)
}
