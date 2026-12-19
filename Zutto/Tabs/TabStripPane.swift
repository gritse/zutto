//
//  TabStripPane.swift
//  Zutto
//

/// One pane of a two-pane tab as the strip shows it, in its half of the tab.
nonisolated struct TabStripPane: Equatable, Sendable {
    /// What the pane is called, as a tab of its own would be.
    let label: String

    /// Whether the label is neither a name nor a title, which loses its start where it
    /// does not fit.
    let isFallbackLabel: Bool

    /// What the pane's dot says, or `nil` when it has none.
    let signal: TabSignal?

    /// Whether it is the pane that has the focus, or had it last: its title is the
    /// stronger one.
    let isActive: Bool
}
