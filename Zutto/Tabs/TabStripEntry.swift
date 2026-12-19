//
//  TabStripEntry.swift
//  Zutto
//

/// One entry of the tab strip, a tab or a split of several panes, as the strip shows
/// it: what it says, how it stands among its neighbours, and what can be done to it.
/// The entries of a strip are worked out together, once for each change to the
/// workspace, and not by every tab's view each time it is drawn.
nonisolated struct TabStripEntry: Identifiable, Equatable, Sendable {
    /// The entry's earliest tab (`TabEntry.id`).
    let id: WorkspaceTab.ID

    /// What the tab is called, of a split the active pane: its name, or else its
    /// terminal's title, or else its position in the strip or the directory its shell
    /// is in.
    let label: String

    /// Whether the label is neither a name nor a title. Such a label can be a directory,
    /// which is told apart by its end, so it loses its start where it does not fit.
    let isFallbackLabel: Bool

    /// What the tab's dot says, of a split the most urgent among its panes, or `nil`
    /// when it has no dot.
    let signal: TabSignal?

    /// What its label shows: one tab, two panes, or more.
    var content: TabStripContent = .tab

    /// How many tabs' room it takes in the strip: two for two panes, each half as wide
    /// as a tab, one otherwise.
    var shares: Int {
        if case .pair = content {
            return 2
        }

        return 1
    }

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

    /// Whether its menu has Merge with ▸ and Unsplit All: only in a workspace whose
    /// split tabs can be arranged now.
    var offersArranging = false

    /// The entries it can be merged with, by id, for Merge with ▸, which names them as
    /// the strip's targets do (`WorkspacesState.tabStripMergeTargets`), so that a title
    /// that changes changes no other entry.
    var mergeTargets: [WorkspaceTab.ID] = []

    /// Whether it is a split, for Unsplit All.
    var canUnsplit = false

    /// The entries it can be merged with, as the strip's targets name them.
    func mergeTargets(among targets: [TabStripMergeTarget]) -> [TabStripMergeTarget] {
        targets.filter { mergeTargets.contains($0.id) }
    }

    /// What a menu calls the entry: its label, of two panes both, as the strip shows
    /// them.
    var menuLabel: String {
        guard case .pair(let first, let second) = content else {
            return label
        }

        return first.label + " | " + second.label
    }
}
