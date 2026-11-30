//
//  TabStrip.swift
//  Hangar
//

import SwiftUI

/// The row of a workspace's tabs, styled like the macOS window tab bar: equal-width
/// tabs across the full width, with a button to add one at the end.
struct TabStrip: View {
    let tabs: [WorkspaceTab]
    let selection: WorkspaceTab.ID?

    /// Whether a tab without a name or a title shows its position. Otherwise it shows
    /// the directory its shell is in.
    var isNumbered = true

    /// Which keys select a tab, to show them at the tab's trailing edge.
    var keybindings = Keybindings()

    let send: (TabsAction) -> Void

    /// How tall the strip is: a tab and the space around it. The "+" is a circle of that size.
    private static let height: CGFloat = 28

    /// The tab whose rename popover is open.
    @State private var renaming: WorkspaceTab.ID?

    var body: some View {
        HStack(spacing: 6) {
            // The tabs hold the gaps between them, so a click anywhere in the bar lands on one.
            HStack(spacing: 0) {
                ForEach(tabs.enumerated(), id: \.element.id) { index, tab in
                    TabStripItem(
                        tab: tab,
                        fallbackLabel: tab.fallbackLabel(position: index + 1, isNumbered: isNumbered),
                        shortcutHint: shortcutHint(at: index),
                        isSelected: tab.id == selection,
                        showsDivider: showsDivider(after: index),
                        isRenaming: $renaming[is: tab.id],
                        select: { send(.selectTab(tab.id)) },
                        close: { send(.requestCloseTab(tab.id)) },
                        closeOthers: closeOthers(than: tab.id),
                        closeToTheRight: closeToTheRight(of: tab.id),
                        rename: { send(.renameTab(tab.id, $0)) },
                        renameEnded: { send(.focusTerminal) }
                    )
                }
                .reorderableWhereAvailable()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, TabStripItem.gap / 2)
            .background(.quinary.opacity(tabs.isEmpty ? 0 : 1), in: .capsule)
            .reorderContainerWhereAvailable(for: WorkspaceTab.self) { ids, target in
                send(.moveTabs(ids, before: target))
            }

            NewTabButton(diameter: Self.height) {
                send(.newTab)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    /// The keys that select the tab at `index`, written out, or `nil` when no key does.
    private func shortcutHint(at index: Int) -> String? {
        keybindings.stroke(forTabAt: index + 1, isLast: index == tabs.indices.last)?.symbols
    }

    /// What closes every tab but this one, or `nil` when it is the only tab.
    private func closeOthers(than tab: WorkspaceTab.ID) -> (() -> Void)? {
        tabs.ids(otherThan: tab).isEmpty ? nil : { send(.requestCloseOtherTabs(tab)) }
    }

    /// What closes the tabs after this one, or `nil` when it is the last tab.
    private func closeToTheRight(of tab: WorkspaceTab.ID) -> (() -> Void)? {
        tabs.ids(after: tab).isEmpty ? nil : { send(.requestCloseTabsToTheRight(tab)) }
    }

    /// A divider separates two neighboring tabs only when neither of them is the selected one.
    private func showsDivider(after index: Int) -> Bool {
        let next = index + 1

        guard tabs.indices.contains(next) else {
            return false
        }

        return tabs[index].id != selection && tabs[next].id != selection
    }
}

#Preview("Signals") {
    let workspace = Workspace.sample(showing: [.working, .needsInput, .finished, .failed, .idle])

    TabStrip(tabs: workspace.tabs, selection: workspace.selectedTab, send: { _ in })
        .frame(width: 700)
}

#Preview {
    let workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 4)

    TabStrip(tabs: workspace.tabs, selection: workspace.selectedTab, send: { _ in })
        .frame(width: 600)
}
