//
//  PaneDirection.swift
//  Zutto
//

/// Which side of a pane a new one goes, Ghostty's `new_split` words. Compiled into
/// `zutto`, the app's tool, as `AppCommand` names it.
nonisolated enum PaneDirection: String, CaseIterable, Hashable, Sendable {
    case right
    case down
    case left
    case up
}
