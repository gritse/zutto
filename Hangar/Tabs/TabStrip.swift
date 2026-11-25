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

    let send: (TabsAction) -> Void

    /// The tab whose rename popover is open.
    @State private var renaming: WorkspaceTab.ID?

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(tabs.enumerated(), id: \.element.id) { index, tab in
                    TabStripItem(
                        tab: tab,
                        fallbackLabel: tab.fallbackLabel(position: index + 1, isNumbered: isNumbered),
                        isSelected: tab.id == selection,
                        showsDivider: showsDivider(after: index),
                        isRenaming: $renaming[is: tab.id],
                        select: { send(.selectTab(tab.id)) },
                        close: { send(.requestCloseTab(tab.id)) },
                        rename: { send(.renameTab(tab.id, $0)) },
                        renameEnded: { send(.focusTerminal) }
                    )
                }
                .reorderableWhereAvailable()
            }
            .frame(maxWidth: .infinity)
            .padding(2)
            .background(.quinary.opacity(tabs.isEmpty ? 0 : 1), in: .capsule)
            .reorderContainerWhereAvailable(for: WorkspaceTab.self) { ids, target in
                send(.moveTabs(ids, before: target))
            }

            Button("New Tab", systemImage: "plus") {
                send(.newTab)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .labelStyle(.iconOnly)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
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

#Preview {
    let tabs = (1...4).map { WorkspaceTab(id: WorkspaceTab.ID(workspace: 1, number: $0)) }

    TabStrip(tabs: tabs, selection: tabs[3].id, send: { _ in })
        .frame(width: 600)
}
