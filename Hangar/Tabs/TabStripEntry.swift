//
//  TabStripEntry.swift
//  Hangar
//

/// One tab as the tab strip shows it: what it says, how it stands among its neighbours,
/// and what can be done to it. The entries of a strip are worked out together, once
/// for each change to the workspace, and not by every tab's view each time it is drawn.
nonisolated struct TabStripEntry: Identifiable, Equatable, Sendable {
    let id: WorkspaceTab.ID

    /// What the tab is called: its name, or else its terminal's title, or else its
    /// position in the strip or the directory its shell is in.
    let label: String

    /// Whether the label is neither a name nor a title. Such a label can be a directory,
    /// which is told apart by its end, so it loses its start where it does not fit.
    let isFallbackLabel: Bool

    /// What the tab's dot says, or `nil` when the tab has no dot.
    let signal: TabSignal?

    /// The keys that select the tab, such as `⌘1`, or `nil` when no key does.
    let shortcutHint: String?

    let isSelected: Bool

    /// Whether to draw the thin line that separates this tab from the next one: only
    /// between two tabs neither of which is the selected one.
    let showsDivider: Bool

    /// Whether there is another tab to close, for "Close Other Tabs".
    let canCloseOthers: Bool

    /// Whether a tab comes after this one, for "Close Tabs to the Right".
    let canCloseToTheRight: Bool

    /// The name the person gave the tab, which the rename field starts with. Empty
    /// without one.
    let name: String

    /// What the rename field shows while it is empty: what the tab is called without a name.
    let renamePlaceholder: String
}
