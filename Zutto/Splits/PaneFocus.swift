//
//  PaneFocus.swift
//  Zutto
//

/// Which pane of a split takes the focus, Ghostty's `goto_split` words: the one before
/// or after the focused one in the layout's order, going round at its ends. Compiled
/// into `zutto`, the app's tool, as `AppCommand` names it.
nonisolated enum PaneFocus: String, CaseIterable, Hashable, Sendable {
    case previous
    case next
}
