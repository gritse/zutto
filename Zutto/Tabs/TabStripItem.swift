//
//  TabStripItem.swift
//  Zutto
//

import SwiftUI

/// One tab in the strip, styled like a macOS window tab: a centered label, raised above
/// the bar when selected, with a close button at the leading edge while the pointer is over
/// it and the keys that select it at the trailing edge. Renaming it happens in a popover
/// below the tab.
struct TabStripItem: View {
    /// The tab as the strip shows it.
    let entry: TabStripEntry

    @Binding var isRenaming: Bool

    /// Takes what the person does to the tab: selecting it, a new name, a request to
    /// close it or the tabs around it.
    let send: (TabAction) -> Void

    /// The space between two tabs, and between a tab and the edge of the bar.
    static let gap: CGFloat = 2

    @State private var isHovered = false

    var body: some View {
        ZStack(alignment: .leading) {
            switch entry.content {
            case .pair(let first, let second):
                PairTabLabel(first: first, second: second, shortcutHint: entry.shortcutHint, isSelected: entry.isSelected)

            case .split(let sideBySide, let panes):
                // A fallback label can be a directory, which is told apart by its end; a
                // name or a title is told apart by its start.
                TabLabel(text: entry.label, signal: entry.signal, split: (sideBySide, panes), truncatesAtStart: entry.isFallbackLabel, shortcutHint: entry.shortcutHint)

            case .tab:
                TabLabel(text: entry.label, signal: entry.signal, truncatesAtStart: entry.isFallbackLabel, shortcutHint: entry.shortcutHint)
            }

            // A split's close button closes every pane of it, with one question.
            TabCloseButton {
                send(.closeEntryRequested)
            }
            .opacity(isHovered ? 1 : 0)
        }
        .foregroundStyle(entry.isSelected || isHovered ? .primary : .secondary)
        .padding(.horizontal, 4)
        .frame(height: 24)
        .background {
            // The selected tab is a lighter capsule lifted off the bar by a soft shadow.
            Capsule()
                .fill(Color(nsColor: .controlColor))
                .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                .opacity(entry.isSelected ? 1 : 0)
        }
        // The gap around the capsule belongs to the tab, so the whole of its slot in the
        // bar takes clicks, not only the capsule drawn inside it.
        .padding(.horizontal, Self.gap / 2)
        .padding(.vertical, Self.gap)
        .overlay(alignment: .trailing) {
            // Centered in the gap between this tab and the next.
            Rectangle()
                .fill(.separator)
                .frame(width: 1, height: 14)
                .offset(x: 0.5)
                .opacity(entry.showsDivider ? 1 : 0)
        }
        .contentShape(.rect)
        .onTapGesture {
            send(.select)
        }
        // Alongside the single click, so that selecting does not wait for a second click.
        .simultaneousGesture(TapGesture(count: 2).onEnded { isRenaming = true })
        .onMiddleClick {
            send(.closeEntryRequested)
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Rename…") {
                isRenaming = true
            }

            Button("Close Tab") {
                send(.closeEntryRequested)
            }

            Button("Close Other Tabs") {
                send(.closeOthersRequested)
            }
            .disabled(!entry.canCloseOthers)

            Button("Close Tabs to the Right") {
                send(.closeToTheRightRequested)
            }
            .disabled(!entry.canCloseToTheRight)
        }
        .popover(isPresented: $isRenaming, arrowEdge: .bottom) {
            RenamePopover(text: entry.name, placeholder: entry.renamePlaceholder) {
                send(.rename($0))
            }
            .onDisappear {
                send(.renameEnded)
            }
        }
        .accessibilityAddTraits(entry.isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview {
    let entries = [
        TabStripEntry.sample(1, shortcutHint: "⌘1", showsDivider: true),
        .sample(2, label: "Fix the build", signal: .finished, shortcutHint: "⌘2"),
        .sample(3, label: "Deploy", shortcutHint: "⌘3", isSelected: true),
        .sample(4, label: "vim", signal: .needsInput, shortcutHint: "⌘4", content: .split(sideBySide: true, panes: 3)),
        .sample(
            5,
            shortcutHint: "⌘5",
            canCloseToTheRight: false,
            content: .pair(
                TabStripPane(label: "Fix tests", isFallbackLabel: false, signal: .working, isActive: true),
                TabStripPane(label: "~/demo/app", isFallbackLabel: true, signal: nil, isActive: false)
            )
        ),
    ]

    HStack(spacing: 0) {
        ForEach(entries) { entry in
            TabStripItem(entry: entry, isRenaming: .constant(false), send: { _ in })
                .frame(width: 120 * CGFloat(entry.shares))
        }
    }
    .padding(.horizontal, TabStripItem.gap / 2)
    .background(.quinary, in: .capsule)
    .padding()
    .frame(width: 840)
}
