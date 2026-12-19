//
//  PaneMenu.swift
//  Zutto
//

/// What a pane's context menu can do for its pane: which of its items change
/// something now. Every item is there in every pane, greyed out when it cannot, as this
/// Mac's in the old view, where none can.
nonisolated struct PaneMenu: Equatable, Sendable {
    /// Whether Split Right, Down, Left and Up make a pane beside it.
    var splits = false

    /// The sides Move Pane moves it toward, each changing the layout.
    var moves: Set<PaneDirection> = []

    /// Whether Move Pane to New Tab takes it out of a split.
    var movesToNewTab = false

    /// Whether it is a pane of a split, which its last item closes alone ("Close
    /// Pane"), or a tab by itself ("Close Tab").
    var isInASplit = false

    /// A pane with nothing it can do, as one of a workspace of no catalog's.
    static let none = PaneMenu()
}
