//
//  OutlinePopover.swift
//  SidebarOutline
//

import SwiftUI

/// The popover beside a row: see `SidebarOutline.rowPopover`.
struct OutlinePopover<ID: Hashable & Sendable> {
    /// Which one is up, by its own id, and what it points at; `nil` for none.
    let shown: (id: AnyHashable, spot: OutlineSpot<ID>)?

    /// The view that has it, for the place the coordinator keeps.
    let anchor: (OutlinePopoverPlace<ID>) -> AnyView
}
