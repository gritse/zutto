//
//  WorkspacesState+RecentSelections.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// Notes what is selected now, the window's workspace and each workspace's tab,
    /// for the selection to return to when the selected one goes (`RecentSelections`).
    ///
    /// It runs at the end of every action, so it does not matter how a workspace or
    /// tab got selected, and the histories change only with an action that changed a
    /// selection, an id or the workspaces and tabs there are: a change that the
    /// state's comparison sees, though the histories compare equal. A tab that moved
    /// to another workspace keeps its place under its new id, which the action's
    /// `moveSession` effects tell: if it comes back, the selection can return to it.
    /// What closed is forgotten.
    mutating func noteSelections(movedBy effects: [WorkspacesEffect]) {
        var moves: [(old: WorkspaceTab.ID, new: WorkspaceTab.ID)] = []

        for case .tabs(.moveSession(let old, let new)) in effects {
            moves.append((old, new))
        }

        renameInHistories(moves)

        let tabs = Set(allTabs.map(\.id))

        for index in workspaces.indices {
            var recent = workspaces[index].recentTabs

            // Not written back unchanged, which would copy the workspaces on every action.
            if recent.note(workspaces[index].selectedTab, isKept: { tabs.contains($0) }) {
                workspaces[index].recentTabs = recent
            }
        }

        let ids = Set(workspaces.map(\.id))

        recentWorkspaces.note(selection) { ids.contains($0) }
    }

    /// Follows tabs that are known under new ids now in the tab histories of every
    /// workspace, each in its place.
    mutating func renameInHistories(_ moves: [(old: WorkspaceTab.ID, new: WorkspaceTab.ID)]) {
        guard !moves.isEmpty else {
            return
        }

        for index in workspaces.indices {
            var recent = workspaces[index].recentTabs
            var renamed = false

            for move in moves {
                renamed = recent.rename(move.old, to: move.new) || renamed
            }

            if renamed {
                workspaces[index].recentTabs = recent
            }
        }

        // A split tab's kept pane goes with it to its new workspace.
        for move in moves {
            guard let source = workspaces.firstIndex(id: move.old.workspace), workspaces[source].keptActivePanes.remove(move.old) != nil else {
                continue
            }

            if let destination = workspaces.firstIndex(id: move.new.workspace) {
                workspaces[destination].keptActivePanes.insert(move.new)
            }
        }
    }

    /// The tab whose directory a new workspace made on the machine of `section` takes,
    /// with its workspace: the selected tab when the selected workspace is on that
    /// machine, and otherwise the selected tab of the workspace there that was
    /// selected most recently and has one. When none there was selected yet, as after
    /// a launch, which keeps no history, the selected tab of the machine's first
    /// workspace in sight that has one, as `recentWorkspaceInSight` falls back to the
    /// first in sight. `nil` when the machine has no workspace with a tab.
    func recentTab(onMachineOf section: SidebarSection.ID) -> (workspace: Workspace, tab: WorkspaceTab)? {
        let recent = ([selection].compactMap(\.self) + recentWorkspaces.ids).compactMap { workspaces[id: $0] }

        for workspace in recent + shownWorkspaces where SidebarSection.ID(machine: workspace.machine) == section {
            if let selected = workspace.selectedTab, let tab = workspace.tabs[id: selected] {
                return (workspace, tab)
            }
        }

        return nil
    }

    /// The workspace to select in place of one that went out of sight: the one
    /// selected most recently that is in sight, or else the first in sight. `nil`
    /// with none in sight.
    var recentWorkspaceInSight: Workspace.ID? {
        let inSight = shownWorkspaces

        return recentWorkspaces.ids.first { inSight[id: $0] != nil } ?? inSight.first?.id
    }
}
