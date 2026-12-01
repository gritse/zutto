//
//  TabStripRow.swift
//  Hangar
//

import SwiftUI

/// The tabs of a strip side by side, each `tabWidth` points wide, in an order the person
/// can change by dragging. A tab can also be dragged out, onto another workspace in the
/// sidebar. The tabs hold the gaps between them, so a click anywhere in the row lands on one.
struct TabStripRow: View {
    let entries: [TabStripEntry]

    /// How wide each tab is.
    let tabWidth: CGFloat

    /// The tab whose rename popover is open.
    @Binding var renaming: WorkspaceTab.ID?

    let send: (TabsAction) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(entries) { entry in
                TabStripItem(entry: entry, isRenaming: $renaming[is: entry.id]) { action in
                    send(.tab(entry.id, action))
                }
                .frame(width: tabWidth)
            }
            .reorderableWhereAvailable()
        }
        .padding(.horizontal, TabStripItem.gap / 2)
        .reorderContainerWhereAvailable(for: WorkspaceTab.self) { ids, target in
            send(.moveTabs(ids, before: target))
        }
        .tabDragContainerWhereAvailable()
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
