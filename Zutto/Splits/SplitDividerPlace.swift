//
//  SplitDividerPlace.swift
//  Zutto
//

import CoreGraphics
import ZuttoRelay

/// A divider of the pane area: the node of a split it divides, and where that node is
/// in the unit square.
nonisolated struct SplitDividerPlace: Identifiable, Equatable, Sendable {
    /// The split's id.
    let split: String

    /// The node it divides, from the root.
    let path: [SplitBranch]

    /// Side by side, the divider standing, or one above the other, lying.
    let axis: CatalogSplitAxis

    /// The node's room, in the unit square of the pane area.
    let rect: CGRect

    /// What the node's first part takes of its room.
    let ratio: Double

    var id: [SplitBranch] {
        path
    }
}
