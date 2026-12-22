//
//  SidebarPopover.swift
//  Zutto
//

import SidebarOutline

/// The popover that is up in the sidebar, of which there is one: a workspace's or a
/// folder's name, beside its row, or a workspace's icon, beside that.
nonisolated enum SidebarPopover: Hashable, Identifiable, Sendable {
    case rename(SidebarRowID)
    case icon(SidebarRowID)

    var id: Self { self }

    /// The row it is of.
    var row: SidebarRowID {
        switch self {
        case .rename(let row), .icon(let row): row
        }
    }

    /// What it points at.
    var spot: OutlineSpot<SidebarRowID> {
        switch self {
        case .rename(let row): .row(row)
        case .icon(let row): .icon(row)
        }
    }
}
