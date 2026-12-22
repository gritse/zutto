//
//  TodayRows.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The rows of one parent in today's sidebar, a folder's in a disclosure group.
struct TodayRows: View {
    let nodes: [DemoNode]
    @Bindable var store: DemoStore

    var body: some View {
        ForEach(nodes) { node in
            if node.item.kind == .folder {
                DisclosureGroup(isExpanded: $store[isExpanded: node.id]) {
                    TodayRows(nodes: node.children, store: store)
                } label: {
                    DemoFolderRow(item: node.item, store: store)
                        .contextMenu {
                            DemoRowMenu(id: node.id, store: store)
                        }
                        .gesture(TapGesture().onEnded { store.setExpanded(node.id, !node.isExpanded) })
                        .selectionDisabled()
                }
            } else {
                DemoWorkspaceRow(item: node.item, store: store)
                    .dropDestination(for: DemoTab.self) { tabs, _ in
                        store.drop(tabs, on: node.id)
                    }
            }
        }
    }
}

#Preview {
    List {
        TodayRows(nodes: DemoContent.looks.groups[0].children, store: DemoStore(content: .looks, showsOutline: false))
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 500)
}
