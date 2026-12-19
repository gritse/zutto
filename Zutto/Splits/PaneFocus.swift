//
//  PaneFocus.swift
//  Zutto
//

/// Which pane of a split takes the focus, Ghostty's `goto_split` words: the one before
/// or after the focused one in the layout's order, going round at its ends, or the one
/// that borders it on a side. Compiled into `zutto`, the app's tool, as `AppCommand`
/// names it.
nonisolated enum PaneFocus: String, CaseIterable, Hashable, Sendable {
    case previous
    case next
    case left
    case right
    case up
    case down

    /// The side a pane is looked for on, for the four that go by where the panes are.
    var direction: PaneDirection? {
        switch self {
        case .previous, .next: nil
        case .left: .left
        case .right: .right
        case .up: .up
        case .down: .down
        }
    }
}
