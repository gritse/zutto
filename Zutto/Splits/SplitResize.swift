//
//  SplitResize.swift
//  Zutto
//

/// A divider being dragged: which split, the node it divides and the ratio it is at
/// now. The window lays it over the catalog's layout while the drag goes on, and asks
/// the agent once it ends.
nonisolated struct SplitResize: Equatable, Sendable {
    /// The split's id.
    let split: String

    /// The node the divider divides, from the root.
    let path: [SplitBranch]

    /// What the node's first part takes of its room, as the catalog keeps a ratio.
    let ratio: Double
}
