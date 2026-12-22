//
//  WorkspacesStore+Sidebar.swift
//  Zutto
//

import Foundation

// What the person does with the sidebar's rows, as the outline tells it.

extension WorkspacesStore {
    /// Collapses a group or a folder, or expands it.
    func setExpanded(_ row: SidebarRowID, _ isExpanded: Bool) {
        switch row {
        case .section(let section): send(.machine(section, .setExpanded(isExpanded)))
        case .folder(let folder): send(.folder(folder, .setExpanded(isExpanded)))
        case .workspace: break
        }
    }

    /// Whether a dragged tab can be dropped on a row.
    func takesTabs(on row: SidebarRowID) -> Bool {
        if case .workspace(let id) = row { tabDropTargets.contains(id) } else { false }
    }

    /// Moves the tabs dropped on a workspace's row to it: each is a `DraggedTab` as the tab
    /// strip's drag has it on the pasteboard.
    func dropTabs(_ tabs: [Data], on row: SidebarRowID) {
        guard case .workspace(let id) = row else {
            return
        }

        let tabs = tabs.compactMap { try? JSONDecoder().decode(DraggedTab.self, from: $0) }

        send(.workspace(id, .tabsDropped(tabs.map(\.id))))
    }
}
