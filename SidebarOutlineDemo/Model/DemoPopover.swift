//
//  DemoPopover.swift
//  SidebarOutlineDemo
//

import SidebarOutline

/// A popover beside a row, of which one is up at a time, as in Zutto.
enum DemoPopover: Hashable, Identifiable {
    case rename(DemoItem.ID)
    case icon(DemoItem.ID)

    var id: Self { self }

    /// What it points at.
    var spot: OutlineSpot<DemoItem.ID> {
        switch self {
        case .rename(let id): .row(id)
        case .icon(let id): .icon(id)
        }
    }
}
