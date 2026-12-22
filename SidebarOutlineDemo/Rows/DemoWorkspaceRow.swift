//
//  DemoWorkspaceRow.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// A workspace's row with what Zutto's `WorkspaceRow` has on it: the icon with its dot,
/// the count, the middle click, and the popovers for its name and its icon.
struct DemoWorkspaceRow: View {
    let item: DemoItem
    @Bindable var store: DemoStore

    var body: some View {
        Label {
            Text(item.name)
                .lineLimit(1)
        } icon: {
            WorkspaceIcon(kind: .symbol(item.symbol), color: item.color, signal: item.signal)
                .popover(isPresented: $store[shows: .icon(item.id)], arrowEdge: .trailing) {
                    DemoIconPopover(id: item.id, store: store)
                }
        }
        .modifier(DemoRowStyle(count: item.count, isInOutline: store.showsOutline))
        .onRowMiddleClick {
            store.note("middle click \(item.id)")
        }
        .popover(isPresented: $store[shows: .rename(item.id)], arrowEdge: .trailing) {
            DemoRenamePopover(id: item.id, store: store)
        }
    }
}

#Preview {
    DemoWorkspaceRow(item: DemoItem(id: "a", kind: .workspace, name: "Build server", count: 2), store: DemoStore(content: .mixed, showsOutline: true))
        .padding()
        .frame(width: 220)
}
