//
//  FindBar.swift
//  Hangar
//

import SwiftUI

/// The find bar along the top of a tab's terminal, in the look of the system's: a search
/// field, where the current match is among all, the two arrows and "Done".
///
/// Typing searches as you type. Return goes to the next match and Shift-Return to the
/// previous one. Escape, like "Done", closes the bar.
struct FindBar: View {
    /// The search of the tab, which the reducer keeps.
    let search: TabSearch

    /// The tab's search text, where the store keeps it. Typing changes it there, and it
    /// can change without typing, when the selection is taken as the search text.
    @Binding var text: String

    let navigate: (SearchDirection) -> Void
    let end: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            FindField(text: $text, summary: search.matches?.summary)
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

            FindNavigationButtons(isEnabled: search.canNavigate, navigate: navigate)

            Button("Done", action: end)
        }
        .controlSize(.small)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
        .onChange(of: search.focusRequests, initial: true) {
            isFocused = true
        }
    }
}

#Preview("Found") {
    FindBar(
        search: TabSearch(text: "error", matches: SearchMatches(index: 2, total: 14)),
        text: .constant("error"),
        navigate: { _ in },
        end: {}
    )
    .frame(width: 520)
}

#Preview("Not found") {
    FindBar(
        search: TabSearch(text: "zebra", matches: SearchMatches(index: 0, total: 0)),
        text: .constant("zebra"),
        navigate: { _ in },
        end: {}
    )
    .frame(width: 520)
}

#Preview("Empty") {
    FindBar(search: TabSearch(), text: .constant(""), navigate: { _ in }, end: {})
        .frame(width: 520)
}
