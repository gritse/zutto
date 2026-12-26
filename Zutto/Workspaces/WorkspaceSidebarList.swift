//
//  WorkspaceSidebarList.swift
//  Zutto
//

import SidebarOutline
import SwiftUI

/// The sidebar's rows, in an outline (`SidebarOutline`): the groups by machine under their
/// headers, or This Mac's rows without them, workspaces and folders in one order. It hands
/// the outline the rows and tells the store what the person does with them, and holds which
/// popover is up beside a row.
struct WorkspaceSidebarList: View {
    @Bindable var store: WorkspacesStore

    @State private var popover: SidebarPopover?

    var body: some View {
        let nodes = store.sidebarNodes
        let offersMenuOnEmptySpace = store.offersNewFolderInEmptySpace
        let workspaceTitle = store.config.workspaceTitle

        SidebarOutline(nodes, selection: $store.sidebarSelection, label: String(localized: "Sidebar")) { row in
            SidebarItemRow(
                row: row,
                workspaceTitle: workspaceTitle,
                rename: { popover = .rename(row.id) },
                send: store.send
            )
            .equatable()
        }
        .onExpansionChange(store.setExpanded)
        .onDoubleClick { popover = .rename($0) }
        .rowActions(isOffered: \.offersActions) { row in
            SidebarRowActions(row: row, send: store.send)
        }
        .rowMenu(isOffered: { id in id.map { nodes.row($0)?.offersMenu == true } ?? offersMenuOnEmptySpace }) { id in
            SidebarRowMenu(
                row: id.flatMap(nodes.row),
                folderMenus: store.folderMenus,
                show: { popover = $0 },
                send: store.send
            )
        }
        .rowPopover($popover, beside: \.spot) { popover in
            SidebarPopoverContent(
                popover: popover,
                row: nodes.row(popover.row),
                workspaceTitle: workspaceTitle,
                send: store.send
            )
        }
        .onMove(type: .zuttoSidebarRow, rule: { store.sidebarDropRule.place(for: $0, in: $1) }) { ids, place in
            if let place = SidebarPlace(place) {
                store.send(.sidebarItemsMoved(ids, to: place))
            }
        }
        .onDrop(of: .zuttoTab, isTaken: store.takesTabs, perform: store.dropTabs)
        .barBelow(store.showsSetAsideNote || !store.config.showsToolbar || store.remotesNotice != nil)
        // Up under the toolbar, where the rows fade out.
        .ignoresSafeArea(edges: .top)
    }
}

#Preview {
    WorkspaceSidebarList(store: .preview())
        .frame(width: 220, height: 300)
}
