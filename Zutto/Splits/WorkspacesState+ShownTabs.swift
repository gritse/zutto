//
//  WorkspacesState+ShownTabs.swift
//  Zutto
//

// The panes on screen: what "the tab in front" was before splits. Every pane of the
// focused tab's entry is shown, so each is attached, seen, heard as one in sight, and
// asked about the clipboard and a pasted image; the focused one is `tabInFront`.

nonisolated extension WorkspacesState {
    /// The panes the window shows: those of the selected workspace's focused entry, in
    /// the layout's order, whether or not the window is in front.
    var shownTabs: [WorkspaceTab.ID] {
        selectedWorkspace?.shownTabs ?? []
    }

    /// The panes the person is looking at: the panes on screen, while they are working
    /// in the window. In a window that is behind another, or of an app that is not in
    /// front, none is being looked at.
    var tabsInSight: [WorkspaceTab.ID] {
        isWindowActive ? shownTabs : []
    }
}
