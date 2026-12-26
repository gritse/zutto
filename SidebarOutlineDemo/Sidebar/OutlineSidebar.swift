//
//  OutlineSidebar.swift
//  SidebarOutlineDemo
//

import SidebarOutline
import SwiftUI

/// The demo's sidebar as an outline, whose rows can be dragged.
struct OutlineSidebar: View {
    @Bindable var store: DemoStore

    var body: some View {
        SidebarOutline(
            nodes(store.isPlain ? store.groups[0].children : store.groups),
            selection: $store.selection,
            label: "Sidebar"
        ) { item in
            DemoItemRow(item: item, store: store)
        }
        .onExpansionChange(store.setExpanded)
        .onDoubleClick { store.popover = .rename($0) }
        .onMove(type: .demoRow, rule: DemoDropRule(items: store.groups).place, perform: store.move)
        .onDrop(of: .demoTab, isTaken: store.takesTabs) { tabs, id in
            store.drop(tabs.compactMap { try? JSONDecoder().decode(DemoTab.self, from: $0) }, on: id)
        }
        .rowMenu(isOffered: store.offersMenu) { id in
            DemoRowMenu(id: id, store: store)
        }
        .rowActions(isOffered: { $0.kind != .workspace }) { item in
            DemoRowActions(item: item, store: store)
        }
        .rowPopover($store.popover, beside: \.spot) { popover in
            switch popover {
            case .rename(let id): DemoRenamePopover(id: id, store: store)
            case .icon(let id): DemoIconPopover(id: id, store: store)
            }
        }
        // Under the toolbar, where the rows fade out, and down to the bar below the rows.
        .ignoresSafeArea(edges: .top)
    }

    private func nodes(_ nodes: [DemoNode]) -> [OutlineNode<DemoItem>] {
        nodes.map { node in
            OutlineNode(
                node.item,
                kind: node.item.kind == .group ? .header : .row,
                isExpandable: node.item.kind != .workspace,
                isExpanded: node.isExpanded,
                isSelectable: node.item.kind == .workspace,
                isDraggable: node.item.kind != .group,
                togglesOnClick: node.item.kind == .folder,
                children: self.nodes(node.children)
            )
        }
    }
}

#Preview {
    OutlineSidebar(store: DemoStore(content: .mixed, showsOutline: true))
        .frame(width: 220, height: 500)
}
