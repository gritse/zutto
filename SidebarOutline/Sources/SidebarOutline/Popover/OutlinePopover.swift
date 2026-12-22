//
//  OutlinePopover.swift
//  SidebarOutline
//

import SwiftUI

/// A popover beside a row: see `SidebarOutline.rowPopover`.
struct OutlinePopover<ID: Hashable & Sendable> {
    /// The item whose popover is up, written with `nil` once it has closed.
    let item: Binding<ID?>

    let content: (ID) -> AnyView
}
