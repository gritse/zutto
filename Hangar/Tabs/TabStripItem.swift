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

    @Binding var isRenaming: Bool

    let select: () -> Void
    let close: () -> Void
    let rename: (String) -> Void

    /// Called when the rename popover has gone away, however it ended.
    let renameEnded: () -> Void

    @State private var isHovered = false

    var body: some View {
        ZStack(alignment: .leading) {
            Text(tab.label ?? fallbackLabel)
                .lineLimit(1)
                // A directory is told apart by its end, a name by its start.
                .truncationMode(tab.label == nil ? .head : .tail)
                .frame(maxWidth: .infinity)
                // Keeps the label clear of the close button and the key hint, and centered.
                .padding(.horizontal, shortcutHint == nil ? 20 : 36)

            TabCloseButton(action: close)
                .opacity(isHovered ? 1 : 0)

            if let shortcutHint {
                Text(shortcutHint)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 6)
                    .accessibilityHidden(true)
            }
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
        .overlay(alignment: .trailing) {
            // Centered in the gap between this tab and the next.
            Rectangle()
                .fill(.separator)
                .frame(width: 1, height: 14)
                .offset(x: 1.5)
                .opacity(showsDivider ? 1 : 0)
        }
        .contentShape(.capsule)
        .onTapGesture(perform: select)
        // Alongside the single click, so that selecting does not wait for a second click.
        .simultaneousGesture(TapGesture(count: 2).onEnded { isRenaming = true })
        .onMiddleClick(perform: close)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Rename…") {
                isRenaming = true
            }

            Button("Close Tab", action: close)
        }
        .popover(isPresented: $isRenaming, arrowEdge: .bottom) {
            RenamePopover(
                text: tab.name ?? "",
                placeholder: tab.title ?? fallbackLabel,
                commit: rename
            )
            .onDisappear(perform: renameEnded)
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview {
    let tabs = [
        WorkspaceTab(id: WorkspaceTab.ID(workspace: 1, number: 1)),
        WorkspaceTab(id: WorkspaceTab.ID(workspace: 1, number: 2), title: "~/Projects"),
        WorkspaceTab(id: WorkspaceTab.ID(workspace: 1, number: 3), name: "Deploy", title: "vim"),
    ]

    HStack(spacing: 2) {
        ForEach(tabs.enumerated(), id: \.element.id) { index, tab in
            TabStripItem(
                tab: tab,
                fallbackLabel: (index + 1).formatted(),
                shortcutHint: "⌘\(index + 1)",
                isSelected: index == 2,
                showsDivider: index == 0,
                isRenaming: .constant(false),
                select: {},
                close: {},
                rename: { _ in },
                renameEnded: {}
            )
        }
    }
    .padding(2)
    .background(.quinary, in: .capsule)
    .padding()
    .frame(width: 400)
}
