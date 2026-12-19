//
//  SplitResize.swift
//  Zutto
//

/// A divider being dragged: which split, the node it divides, the ratio it is at now,
/// and the split's panes when the drag began. The window lays it over the split's
/// layout while the drag goes on, asks the agent once it ends, and forgets it when the
/// split goes or its panes change meanwhile, as the drag's end may never come.
nonisolated struct SplitResize: Equatable, Sendable {
    /// The split's id.
    let split: String

    /// The node the divider divides, from the root.
    let path: [SplitBranch]

    /// What the node's first part takes of its room, as the catalog keeps a ratio.
    let ratio: Double

    /// The sessions of the split's panes, in the layout's order, when the drag began.
    let sessions: [String]
}
