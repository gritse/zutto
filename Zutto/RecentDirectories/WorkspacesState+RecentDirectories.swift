//
//  WorkspacesState+RecentDirectories.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// The directory in front of the person: the one the focused tab's shell is in,
    /// while they work in the window. `nil` while another app, another window, a sheet
    /// or an alert has the keyboard.
    ///
    /// A catalog's tab counts only while it is attached here and its agent is reached:
    /// one that another Zutto took is worked in there, and without the agent nobody
    /// tells where its shell is.
    var directoryInFront: RecentDirectory? {
        guard isWindowKey, isWindowActive, let workspace = selectedWorkspace, let selected = workspace.selectedTab else {
            return nil
        }

        guard let tab = workspace.tabs[id: selected], let path = tab.directory, canAskCatalog(of: workspace) else {
            return nil
        }

        if let relay = tab.relay, relay.phase != .attached {
            return nil
        }

        return RecentDirectory(machine: workspace.machine, path: path)
    }

    /// Has the recent directories follow what is in front of the person. It runs after
    /// every action, so it does not matter whether the tab, the workspace, the pane, the
    /// directory or the window in front changed. What the agents told of the shells that
    /// were started in a listed directory is looked at too.
    mutating func followDirectoryInFront() -> [WorkspacesEffect] {
        let settled = settleAwaitedDirectories()

        return settled + recentDirectories.follow(front: directoryInFront).map(WorkspacesEffect.recentDirectories)
    }
}
