//
//  DemoWorkspaceRow.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// A workspace's row with what Zutto's `WorkspaceRow` has on it: the icon with its dot,
/// the count, the drop of tabs, the middle click and the rename popover.
struct DemoWorkspaceRow: View {
    let item: DemoItem
    @Bindable var store: DemoStore

    var body: some View {
        Label {
            Text(item.name)
                .lineLimit(1)
        } icon: {
            WorkspaceIcon(kind: .symbol(item.symbol), color: item.color, signal: item.signal)
        }
        .modifier(DemoRowStyle(count: item.count, isInOutline: store.showsOutline))
        .dropDestination(for: String.self) { tabs, _ in
            store.drop(tabs, on: item.id)
        }
        .onRowMiddleClick {
            store.note("middle click \(item.id)")
        }
        .popover(isPresented: $store[isRenaming: item.id], arrowEdge: .trailing) {
            DemoRenamePopover(id: item.id, store: store)
        }
    }
}

#Preview {
    DemoWorkspaceRow(item: DemoItem(id: "a", kind: .workspace, name: "Build server", count: 2), store: DemoStore(content: .mixed, showsOutline: true))
        .padding()
        .frame(width: 220)
}
