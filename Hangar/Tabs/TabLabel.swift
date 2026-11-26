//
//  TabLabel.swift
//  Hangar
//

import SwiftUI

/// The text of a tab: its label in the middle and the keys that select the tab at the
/// trailing edge. The keys are shown only while the whole label fits beside them; in a
/// narrower tab the label has the space to itself. A tab that runs Claude Code has its
/// mark in front of the label, and a tab that asks for attention has that mark after it.
struct TabLabel: View {
    let text: String

    /// Whether the tab is marked as running Claude Code.
    var showsClaudeCodeMark = false

    /// Whether Claude Code is at work in the tab.
    var isClaudeCodeWorking = false

    /// Why the tab asks for attention, or `nil` when it does not.
    var attention: Attention?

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
                .padding(.horizontal, 6)
            }

            // Clear of the close button, which appears at the leading edge.
            label
                .padding(.horizontal, 20)
        }
        .lineLimit(1)
    }

    private var label: some View {
        HStack(spacing: 4) {
            if showsClaudeCodeMark {
                ClaudeCodeMark(isWorking: isClaudeCodeWorking)
            }

            Text(text)
                .truncationMode(truncatesAtStart ? .head : .tail)

            if let attention {
                AttentionMark(attention: attention)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview("Wide") {
    VStack {
        TabLabel(text: "Deploy", truncatesAtStart: false, shortcutHint: "⌘1")
        TabLabel(text: "~/Documents/XCode Apps/Hangar", truncatesAtStart: true, shortcutHint: "⌃⌥⇧⌘1")
        TabLabel(text: "No keys", truncatesAtStart: false, shortcutHint: nil)
        TabLabel(text: "Fix the build", showsClaudeCodeMark: true, truncatesAtStart: false, shortcutHint: "⌘3")

        TabLabel(
            text: "Review the pull request",
            showsClaudeCodeMark: true,
            isClaudeCodeWorking: true,
            attention: .needsInput,
            truncatesAtStart: false,
            shortcutHint: "⌘4"
        )
    }
    .frame(width: 320)
    .padding()
}

#Preview("Narrow") {
    VStack {
        TabLabel(text: "a rather long name for a single tab", truncatesAtStart: false, shortcutHint: "⌃⌥⇧⌘1")
        TabLabel(text: "~/Documents/XCode Apps/Hangar", truncatesAtStart: true, shortcutHint: "⌘2")
        TabLabel(text: "a long name for a session", showsClaudeCodeMark: true, truncatesAtStart: false, shortcutHint: "⌘3")
    }
    .frame(width: 150)
    .padding()
}
