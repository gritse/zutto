//
//  WorkspacesState+RecentSelections.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// Notes what is selected now, the window's workspace and each workspace's tab,
    /// for the selection to return to when the selected one goes (`RecentSelections`).
    ///
    /// It runs after every action, so it does not matter how a workspace or tab got
    /// selected. A tab that moved to another workspace keeps its place under its new
    /// id, which the action's `moveSession` effects tell: if it comes back, the
    /// selection can return to it. What closed is forgotten.
    mutating func noteSelections(movedBy effects: [WorkspacesEffect]) {
        var moves: [(old: WorkspaceTab.ID, new: WorkspaceTab.ID)] = []

        for case .tabs(.moveSession(let old, let new)) in effects {
            moves.append((old, new))
        }

        let tabs = Set(allTabs.map(\.id))

        for index in workspaces.indices {
            var recent = workspaces[index].recentTabs

            for move in moves {
                recent.rename(move.old, to: move.new)
            }

            let changed = recent.note(workspaces[index].selectedTab) { tabs.contains($0) }

            // Not written back unchanged, which would copy the workspaces on every action.
            if changed || !moves.isEmpty {
                workspaces[index].recentTabs = recent
            }
        }

        let ids = Set(workspaces.map(\.id))

        recentWorkspaces.note(selection) { ids.contains($0) }
    }
}
