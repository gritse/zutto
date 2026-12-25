//
//  WorkspacesState+CatalogMoving.swift
//  Zutto
//

import ZuttoRelay

// What the person moves of a catalog's: its workspaces and folders to another place in
// its one order, and tabs to another of its workspaces. Asked and shown as every change to
// a catalog is (`WorkspacesState+CatalogEditing`). Which `move`s a move is, is the
// catalog's to say (`MachineCatalog+Changes`): the window finds the catalog's ids of
// its rows and tabs, and the workspaces the tabs leave.

nonisolated extension WorkspacesState {
    /// Asks for workspaces and folders of a catalog to be moved to a place of the sidebar,
    /// keeping the order they are listed in, as the catalog words such a move
    /// (`MachineCatalog.moving(items:before:inFolder:)`). What is of another machine, or
    /// gone, is left out, and nothing is asked for a place that is gone, its folder or
    /// the row to stand before, or when nothing would move.
    mutating func askToMove(_ ids: [SidebarRowID], to place: SidebarPlace, on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard let known = catalog.machines[machine] else {
            return []
        }

        var before: String?

        if let row = place.before {
            guard let id = catalogID(of: row, on: machine) else {
                return []
            }

            before = id
        }

        let picked = ids.compactMap { catalogID(of: $0, on: machine) }
        let requests = known.moving(items: picked, before: before, inFolder: place.folder)

        guard !requests.isEmpty else {
            return []
        }

        return askForChanges(requests, on: machine)
    }

    /// The catalog's id of a row of the sidebar, or `nil` for one of another machine, one
    /// that is gone and a header.
    private func catalogID(of row: SidebarRowID, on machine: CatalogMachine) -> String? {
        switch row {
        case .workspace(let id):
            guard let workspace = workspaces[id: id], catalogMachine(of: workspace) == machine else {
                return nil
            }

            return workspace.catalog?.workspace

        case .folder(let id):
            return id.machine == machine ? id.folder : nil

        case .section:
            return nil
        }
    }

    /// Asks for tabs of a catalog's workspaces to move to the end of another of the
    /// same catalog, from workspace to workspace in the order of the sidebar, and in
    /// the order of the strip within each. The mirror moves them with their sessions,
    /// under new ids. A tab of a split takes the whole split along, which arrives as
    /// the same split. A tab of another machine, or of none, stays where it is.
    ///
    /// - Returns: The effects, and the workspaces the tabs were taken from.
    mutating func askToMoveCatalogTabs(_ ids: [WorkspaceTab.ID], to target: Workspace.ID) -> (effects: [WorkspacesEffect], sources: [Workspace.ID]) {
        guard let destination = workspaces[id: target], let ref = destination.catalog, let machine = catalogMachine(of: destination) else {
            return ([], [])
        }

        guard let known = catalog.machines[machine], known.view != nil else {
            return ([], [])
        }

        let picked = Set(ids)
        let sources = workspaces.filter { $0.id != target && $0.catalog != nil && catalogMachine(of: $0) == machine }
        var moving: [String] = []
        var taken: [Workspace.ID] = []

        for source in sources {
            // A split moves whole (`MachineCatalog.moving(sessions:toEndOf:)`), so its
            // workspace is one the tabs are taken from whichever pane was picked.
            let entries = source.entries.filter { entry in entry.panes.contains(where: picked.contains) }
            let sessions = entries.compactMap { entry in source.session(of: entry.id) }

            if !sessions.isEmpty {
                moving += sessions
                taken.append(source.id)
            }
        }

        return (askForChanges(known.moving(sessions: moving, toEndOf: ref.workspace), on: machine), taken)
    }
}
