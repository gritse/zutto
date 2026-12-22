//
//  OutlinePopoverPlace.swift
//  SidebarOutline
//

import Observation
import SwiftUI

/// Where the popover beside a row points, which follows the row.
@Observable final class OutlinePopoverPlace<ID: Hashable & Sendable> {
    /// The popover that is up, or was last, for as long as it takes to close.
    var id: AnyHashable?

    /// What that one points at.
    @ObservationIgnored var spot: OutlineSpot<ID>?

    /// Where that is, from the outline's top leading corner, or `nil` while its item has
    /// no row.
    var frame: CGRect?
}
