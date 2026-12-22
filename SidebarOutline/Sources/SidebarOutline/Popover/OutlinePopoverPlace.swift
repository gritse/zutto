//
//  OutlinePopoverPlace.swift
//  SidebarOutline
//

import Observation
import SwiftUI

/// Where the popover beside a row points, which follows the row.
@Observable final class OutlinePopoverPlace<ID: Hashable & Sendable> {
    /// The item the popover is up for, or was last, for as long as it takes to close.
    var id: ID?

    /// The item's row, from the outline's top leading corner, or `nil` while it has none.
    var frame: CGRect?
}
