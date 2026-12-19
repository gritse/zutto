//
//  PaneDirection.swift
//  Zutto
//

/// A side of a pane: where a new one goes, Ghostty's `new_split` words, and where Move
/// Pane takes one, `move_pane`'s. Compiled into `zutto`, the app's tool, as
/// `AppCommand` names it.
nonisolated enum PaneDirection: String, CaseIterable, Hashable, Sendable {
    case right
    case down
    case left
    case up
}
