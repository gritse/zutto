//
//  SplitArrangement.swift
//  Zutto
//

/// How the person asked to arrange a catalog's split tabs: what the pane menu, the
/// strip's menu and their commands hand the window to ask the agent for, worked out
/// there from the catalog's own layouts (`WorkspacesState+CatalogSplitting`).
nonisolated enum SplitArrangement: Equatable, Sendable {
    /// A pane moved toward a side: swapped with the pane that borders it there, or
    /// put along that whole side of the tab (`CatalogSplitNode.moving(_:toward:)`).
    case movePane(WorkspaceTab.ID, PaneDirection)

    /// A pane taken out of its split, a tab of its own right after the split's tab.
    case movePaneToNewTab(WorkspaceTab.ID)

    /// Every pane of a tab's split a tab of its own.
    case unsplit(WorkspaceTab.ID)

    /// A tab, a split or not, joined with another: the first keeps its place and is on
    /// the left, the other's panes on its right.
    case merge(WorkspaceTab.ID, with: WorkspaceTab.ID)

    /// The tab it is asked on.
    var tab: WorkspaceTab.ID {
        switch self {
        case .movePane(let tab, _), .movePaneToNewTab(let tab), .unsplit(let tab), .merge(let tab, _): tab
        }
    }
}
