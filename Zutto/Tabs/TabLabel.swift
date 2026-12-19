//
//  TabLabel.swift
//  Zutto
//

import SwiftUI

/// The text of a tab: its label in the middle and the keys that select the tab at the
/// trailing edge. The keys are shown only while the whole label fits beside them; in a
/// narrower tab the label has the space to itself. Tabs with the same label and the same
/// width decide alike, whichever digit their keys have. A tab whose program reports what it
/// is doing has a dot in front of the label, centered together with it.
struct TabLabel: View {
    let text: String

    /// What the tab's dot says, or `nil` when the tab has no dot.
    var signal: TabSignal?

    /// For a tab of three panes or more, whether it is divided side by side and how
    /// many panes it has, shown as an icon before the dot; `nil` for a tab.
    var split: (sideBySide: Bool, panes: Int)?

    /// Whether a text that does not fit loses its start, as a directory should, and not its end.
    let truncatesAtStart: Bool

    /// The keys that select the tab, such as `⌘1`, or `nil` when no key does.
    let shortcutHint: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if let shortcutHint {
                HStack(spacing: 6) {
                    // An unseen copy of the hint on the other side keeps the label centered.
                    Text(shortcutHint)
                        .hidden()

                    label

                    Text(shortcutHint)
                        .accessibilityHidden(true)
                }
                // Every digit as wide as the next, so that ⌘1 takes the room ⌘8 does. With
                // the font's own digits a 1 is narrower, and of several tabs with the same
                // label and width only the first had room for its hint.
                .monospacedDigit()
                .padding(.horizontal, 6)
            }

            // Clear of the close button, which appears at the leading edge.
            label
                .padding(.horizontal, 20)
        }
        .lineLimit(1)
    }

    private var label: some View {
        HStack(spacing: 6) {
            if let split {
                SplitLayoutIcon(sideBySide: split.sideBySide, panes: split.panes)
            }

            if let signal {
                SignalDot(signal: signal)
            }

            Text(text)
                .truncationMode(truncatesAtStart ? .head : .tail)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview("Wide") {
    VStack {
        TabLabel(text: "Deploy", truncatesAtStart: false, shortcutHint: "⌘1")
        TabLabel(text: "~/Documents/XCode Apps/Zutto", truncatesAtStart: true, shortcutHint: "⌃⌥⇧⌘1")
        TabLabel(text: "No keys", truncatesAtStart: false, shortcutHint: nil)
        TabLabel(text: "Fix the build", signal: .idle, truncatesAtStart: false, shortcutHint: "⌘3")
        TabLabel(text: "Run the tests", signal: .working, truncatesAtStart: false, shortcutHint: "⌘4")
        TabLabel(text: "Review the pull request", signal: .needsInput, truncatesAtStart: false, shortcutHint: "⌘5")
        TabLabel(text: "Write the notes", signal: .finished, truncatesAtStart: false, shortcutHint: "⌘6")
        TabLabel(text: "Deploy", signal: .failed, truncatesAtStart: false, shortcutHint: "⌘7")
    }
    .frame(width: 320)
    .padding()
}

#Preview("Same label, same width") {
    HStack(spacing: 0) {
        ForEach(1...4, id: \.self) { position in
            TabLabel(text: "~/MyProjects/zutto", truncatesAtStart: true, shortcutHint: "⌘\(position)")
                .frame(width: 185)
        }
    }
    .padding()
}

#Preview("Narrow") {
    VStack {
        TabLabel(text: "a rather long name for a single tab", truncatesAtStart: false, shortcutHint: "⌃⌥⇧⌘1")
        TabLabel(text: "~/Documents/XCode Apps/Zutto", truncatesAtStart: true, shortcutHint: "⌘2")
        TabLabel(text: "a long name for a session", signal: .working, truncatesAtStart: false, shortcutHint: "⌘3")
    }
    .frame(width: 150)
    .padding()
}
