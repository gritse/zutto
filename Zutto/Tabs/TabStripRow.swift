//
//  TabStripRow.swift
//  Zutto
//

import SwiftUI

/// The tabs of a strip side by side, each `tabWidth` points wide, in an order the person
/// can change by dragging. A tab can also be dragged out, onto another workspace in the
/// sidebar. The tabs hold the gaps between them, so a click anywhere in the row lands on one.
struct TabStripRow: View {
    let entries: [TabStripEntry]

    /// How wide each tab is: a two-pane tab takes two of these.
    let tabWidth: CGFloat

    /// The tab whose rename popover is open.
    @Binding var renaming: WorkspaceTab.ID?

    /// What the entries' Merge with ▸ calls each entry.
    var mergeTargets: [TabStripMergeTarget] = []

    let send: (TabsAction) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(entries) { entry in
                TabStripItem(entry: entry, isRenaming: $renaming[is: entry.id], mergeTargets: mergeTargets) { action in
                    send(.tab(entry.id, action))
                }
                .frame(width: tabWidth * CGFloat(entry.shares))
            }
            .reorderable()
        }
        .padding(.horizontal, TabStripItem.gap / 2)
        .reorderContainer(for: WorkspaceTab.self) { difference in
            switch difference.destination.position {
            case .before(let target):
                send(.moveTabs(difference.sources, before: target))

            case .end:
                send(.moveTabs(difference.sources, before: nil))
            }
        }
        .tabDragContainer()
    }
}

#Preview {
    TabStripRow(
        entries: Workspace.sample(tabs: [1, 2, 3], selected: 2).tabStripEntries(),
        tabWidth: 140,
        renaming: .constant(nil),
        send: { _ in }
    )
    .background(.quinary, in: .capsule)
    .padding()
}
