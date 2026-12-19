//
//  ShownPanes.swift
//  Zutto
//

/// The panes of the selected workspace's focused entry, as the pane area shows them:
/// one for a tab of its own, each of a split's with the dividers between them.
nonisolated struct ShownPanes: Equatable, Sendable {
    let panes: [ShownPane]

    let dividers: [SplitDividerPlace]
}
