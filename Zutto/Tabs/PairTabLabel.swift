//
//  PairTabLabel.swift
//  Zutto
//

import SwiftUI

/// The label of a tab of two panes: each pane's dot and title centred in its half,
/// a `|` in the exact middle between them, and the keys that select the tab once, at
/// the trailing edge, while both titles fit beside them. The focused pane's title is
/// in the tab's own style, the other one a step dimmer.
struct PairTabLabel: View {
    let first: TabStripPane
    let second: TabStripPane

    /// The keys that select the tab, such as `⌘1`, or `nil` when no key does.
    let shortcutHint: String?

    /// Whether the tab is the selected one, whose dimmer title is `.secondary`, and
    /// not `.tertiary`.
    let isSelected: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if let shortcutHint {
                HStack(spacing: 6) {
                    // An unseen copy of the hint on the other side keeps the halves even.
                    Text(shortcutHint)
                        .hidden()

                    halves

                    Text(shortcutHint)
                        .accessibilityHidden(true)
                }
                .monospacedDigit()
                .padding(.horizontal, 6)
            }

            // Clear of the close button, which appears at the leading edge.
            halves
                .padding(.horizontal, 20)
        }
        .lineLimit(1)
    }

    private var halves: some View {
        HStack(spacing: 6) {
            half(first)

            Text(verbatim: "|")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)

            half(second)
        }
    }

    private func half(_ pane: TabStripPane) -> some View {
        HStack(spacing: 6) {
            if let signal = pane.signal {
                SignalDot(signal: signal)
            }

            // The active pane's title in the tab's own style, the other one a step dimmer.
            if pane.isActive {
                Text(pane.label)
                    .truncationMode(pane.isFallbackLabel ? .head : .tail)
            } else {
                Text(pane.label)
                    .truncationMode(pane.isFallbackLabel ? .head : .tail)
                    .foregroundStyle(isSelected ? .secondary : .tertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    VStack {
        PairTabLabel(
            first: TabStripPane(label: "Fix tests", isFallbackLabel: false, signal: .working, isActive: true),
            second: TabStripPane(label: "~/demo/weather-app", isFallbackLabel: true, signal: nil, isActive: false),
            shortcutHint: "⌘2",
            isSelected: true
        )
        .frame(width: 320)

        PairTabLabel(
            first: TabStripPane(label: "a rather long title of a pane", isFallbackLabel: false, signal: .needsInput, isActive: false),
            second: TabStripPane(label: "vim", isFallbackLabel: false, signal: nil, isActive: true),
            shortcutHint: "⌘3",
            isSelected: false
        )
        .frame(width: 200)
    }
    .padding()
}
