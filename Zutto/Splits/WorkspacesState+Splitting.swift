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
