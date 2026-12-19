//
//  WorkspacesState+Splitting.swift
//  Zutto
//

import ZuttoRelay

// Whether a tab can split, the one place that decides it for the commands, the pane's
// menu and the ask: only a catalog's tab with a session, whose agent answers and may be
// asked for sessions, in a split of fewer than the most panes. A workspace of no
// catalog, this Mac's in the old view, never can, and the commands are greyed out
// there, their keys left to the terminal.

nonisolated extension WorkspacesState {
    /// Whether a new pane can be made beside the tab.
    func canSplit(_ tab: WorkspaceTab.ID) -> Bool {
        guard let workspace = workspaces[id: tab.workspace], workspace.catalog != nil, workspace.session(of: tab) != nil else {
            return false
        }

        guard canAskCatalog(of: workspace), let machine = catalogMachine(of: workspace), mayAskForSessions(on: machine) else {
            return false
        }

        return (workspace.entry(of: tab)?.panes.count ?? 1) < CatalogLimits.splitPanes
    }

    /// Whether "Split Right" and its kind would make a pane beside the focused tab.
    var canSplit: Bool {
        focusedTab.map(canSplit) ?? false
    }

    /// Whether the focused tab is a pane of a split, which "Close Pane" closes alone.
    var closesAPane: Bool {
        shownTabs.count > 1
    }
}

nonisolated extension WorkspacesState {
    /// Whether the pointer coming into a pane focuses it: with `focus-follows-mouse`,
    /// in a window that has the keyboard (no sheet or alert of it, which takes the key,
    /// and no rename popover, which does not but has it all the same; a menu that is
    /// open holds the pointer itself), into another pane
    /// on screen, while no question waits, no divider is being dragged, and the focused
    /// pane's find bar is not open, so that what is typed there is never taken away by a
    /// passing pointer, nor the focus by the end of a drag.
    func focusFollowsPointer(into tab: WorkspaceTab.ID) -> Bool {
        guard config.focusFollowsMouse, isWindowKey, isWindowActive, renamePopovers.isEmpty, splitResize == nil, let workspace = selectedWorkspace else {
            return false
        }

        guard tab != workspace.selectedTab, shownTabs.contains(tab) else {
            return false
        }

        return closing.confirmation == nil && clipboardSheet == nil && workspace.selectedSearch == nil
    }
}
