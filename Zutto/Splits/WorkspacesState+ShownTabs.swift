//
//  WorkspacesState+ShownTabs.swift
//  Zutto
//

// The panes on screen: what "the tab in front" was before splits. Every pane of the
// focused tab's entry is shown, so each is attached, seen, heard as one in sight, and
// asked about the clipboard and a pasted image; the focused one is `focusedTab`.

nonisolated extension WorkspacesState {
    /// The focused pane: the selected tab of the selected workspace.
    var focusedTab: WorkspaceTab.ID? {
        selectedWorkspace?.selectedTab
    }

    /// The panes the window shows: those of the selected workspace's focused entry, in
    /// the layout's order, whether or not the window is in front.
    var shownTabs: [WorkspaceTab.ID] {
        selectedWorkspace?.shownTabs ?? []
    }

    /// The panes on screen, the focused one first, then the others in the layout's
    /// order: the order they are attached and their clipboard questions are shown in.
    var shownTabsFocusedFirst: [WorkspaceTab.ID] {
        guard let focused = focusedTab else {
            return []
        }

        return [focused] + shownTabs.filter { $0 != focused }
    }

    /// The panes the person is looking at: the panes on screen, while they are working
    /// in the window. In a window that is behind another, or of an app that is not in
    /// front, none is being looked at.
    var tabsInSight: [WorkspaceTab.ID] {
        isWindowActive ? shownTabs : []
    }
}

nonisolated extension WorkspacesState {
    /// Whether a `goto_split` would focus another pane now.
    func canSelectPane(_ focus: PaneFocus) -> Bool {
        selectedWorkspace?.pane(selectedBy: focus) != nil
    }
}

nonisolated extension WorkspacesState {
    /// Every tab that is a pane of a split, in any workspace, which a question about
    /// closing it calls a pane.
    var panesOfSplits: Set<WorkspaceTab.ID> {
        Set(workspaces.flatMap { workspace in workspace.splits.flatMap(workspace.panes(of:)) })
    }
}
