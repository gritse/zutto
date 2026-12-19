//
//  WorkspacesState+Splitting.swift
//  Zutto
//

import ZuttoRelay

// Whether the focused tab can be split: only a catalog's, whose agent answers, in a
// split of fewer than the most panes. A workspace of no catalog, this Mac's in the old
// view, never can, and the commands are greyed out there, their keys left to the
// terminal.

nonisolated extension WorkspacesState {
    /// Whether "Split Right" and "Split Down" would make a pane.
    var canSplit: Bool {
        guard let workspace = selectedWorkspace, workspace.catalog != nil, let focused = workspace.selectedTab else {
            return false
        }

        guard canAskCatalog(of: workspace), workspace.session(of: focused) != nil else {
            return false
        }

        guard let machine = catalogMachine(of: workspace), mayAskForSessions(on: machine) else {
            return false
        }

        return shownTabs.count < CatalogLimits.splitPanes
    }
}
