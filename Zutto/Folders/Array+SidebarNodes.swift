//
//  Array+SidebarNodes.swift
//  Zutto
//

import SidebarOutline

nonisolated extension [OutlineNode<SidebarRow>] {
    /// The row with this id, at any depth.
    func row(_ id: SidebarRowID) -> SidebarRow? {
        for node in self {
            if node.item.id == id {
                return node.item
            }

            if let row = node.children.row(id) {
                return row
            }
        }

        return nil
    }
}
