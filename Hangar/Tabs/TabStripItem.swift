//
//  TabStripItem.swift
//  Hangar
//

import SwiftUI

/// One tab in the strip, styled like a macOS window tab: a centered label, raised above
/// the bar when selected, with a close button at the leading edge while the pointer is over
/// it and the keys that select it at the trailing edge. Renaming it happens in a popover
/// below the tab.
struct TabStripItem: View {
    let tab: WorkspaceTab

    /// What the tab shows while it has neither a name nor a terminal title: its
    /// position in the strip, or the directory its shell is in.
    let fallbackLabel: String

    /// The keys that select the tab, such as `⌘1`, or `nil` when no key does.
    let shortcutHint: String?

    let isSelected: Bool

    /// Whether to draw the thin line that separates this tab from the next one.
    let showsDivider: Bool

    /// Whether there is another tab to close, for "Close Other Tabs".
    var canCloseOthers = false

    /// Whether a tab comes after this one, for "Close Tabs to the Right".
    var canCloseToTheRight = false

    @Binding var isRenaming: Bool

    /// Takes what the person does to the tab: selecting it, a new name, a request to
    /// close it or the tabs around it.
    let send: (TabAction) -> Void

    /// The space between two tabs, and between a tab and the edge of the bar.
    static let gap: CGFloat = 2

    @State private var isHovered = false

    var body: some View {
        ZStack(alignment: .leading) {
            // A fallback label can be a directory, which is told apart by its end; a
            // name or a title is told apart by its start.
            TabLabel(
                text: tab.label ?? fallbackLabel,
                signal: tab.signal,
                truncatesAtStart: tab.label == nil,
                shortcutHint: shortcutHint
            )

            TabCloseButton {
                send(.closeRequested)
            }
            .opacity(isHovered ? 1 : 0)
        }
        .foregroundStyle(isSelected || isHovered ? .primary : .secondary)
        .padding(.horizontal, 4)
        .frame(height: 24)
        .background {
            // The selected tab is a lighter capsule lifted off the bar by a soft shadow.
            Capsule()
                .fill(Color(nsColor: .controlColor))
                .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                .opacity(isSelected ? 1 : 0)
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
                .opacity(showsDivider ? 1 : 0)
        }
        .contentShape(.rect)
        .onTapGesture {
            send(.select)
        }
        // Alongside the single click, so that selecting does not wait for a second click.
        .simultaneousGesture(TapGesture(count: 2).onEnded { isRenaming = true })
        .onMiddleClick {
            send(.closeRequested)
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Rename…") {
                isRenaming = true
            }

            Button("Close Tab") {
                send(.closeRequested)
            }

            Button("Close Other Tabs") {
                send(.closeOthersRequested)
            }
            .disabled(!canCloseOthers)

            Button("Close Tabs to the Right") {
                send(.closeToTheRightRequested)
            }
            .disabled(!canCloseToTheRight)
        }
        .popover(isPresented: $isRenaming, arrowEdge: .bottom) {
            RenamePopover(text: tab.name ?? "", placeholder: tab.title ?? fallbackLabel) {
                send(.rename($0))
            }
            .onDisappear {
                send(.renameEnded)
            }
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview {
    let tabs = [
        WorkspaceTab(id: WorkspaceTab.ID(workspace: 1, number: 1)),
        WorkspaceTab.sample(id: WorkspaceTab.ID(workspace: 1, number: 2), title: "Fix the build", showing: .finished),
        WorkspaceTab(id: WorkspaceTab.ID(workspace: 1, number: 3), name: "Deploy", title: "vim"),
    ]

    HStack(spacing: 0) {
        ForEach(tabs.enumerated(), id: \.element.id) { index, tab in
            TabStripItem(
                tab: tab,
                fallbackLabel: (index + 1).formatted(),
                shortcutHint: "⌘\(index + 1)",
                isSelected: index == 2,
                showsDivider: index == 0,
                canCloseOthers: true,
                canCloseToTheRight: index < 2,
                isRenaming: .constant(false),
                send: { _ in }
            )
        }
    }
    .padding(.horizontal, TabStripItem.gap / 2)
    .background(.quinary, in: .capsule)
    .padding()
    .frame(width: 400)
}
