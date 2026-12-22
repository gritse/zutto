//
//  WorkspacesState+CatalogMoving.swift
//  Zutto
//

import ZuttoRelay

// What the person moves of a catalog's: its workspaces and folders to another place in
// its one order, and tabs to another of its workspaces. Asked and
// shown as every change to a catalog is (`WorkspacesState+CatalogEditing`).

nonisolated extension WorkspacesState {
    /// Asks for workspaces and folders of a catalog to be moved to a place of the sidebar,
    /// keeping the order they are listed in: those that are in the place's folder first,
    /// or at the top level for none, then those that come from elsewhere. Each `move`'s
    /// index counts the workspaces and folders where it lands, once those before it
    /// moved. What is of another machine, or gone, is left out, and nothing is asked for
    /// a place that is gone: its folder, or the row to stand before.
    ///
    /// Each `move` names the folder it goes to, empty for the top level, also when it is
    /// in it already: without one it would be about wherever the item is once the agent
    /// reads it, and the index for a place another Zutto took it away from meanwhile.
    mutating func askToMove(_ ids: [SidebarRowID], to place: SidebarPlace, on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard let view = catalog.machines[machine]?.view, place.folder.map({ view.folder($0) != nil }) ?? true else {
            return []
        }

        let picked = Set(ids.compactMap { catalogID(of: $0, on: machine) })
        let moving = view.listed.filter { picked.contains($0.id) }
        let siblings = view.siblings(in: place.folder).map(\.id)
        var anchor: String?

        if let before = place.before {
            guard let id = catalogID(of: before, on: machine), let index = siblings.firstIndex(of: id) else {
                return []
            }

            // One that moves itself is no row to stand before: the next one that stays is.
            anchor = siblings[index...].first { !picked.contains($0) }
        }

        let folders = Set(moving.compactMap(\.folder?.id))
        let placements = CatalogEditing.placements(of: moving.map(\.id), before: anchor, among: siblings)

        guard !placements.isEmpty else {
            return []
        }

        let requests = placements.map { placement in
            { (id: Int) -> CatalogRequest in
                folders.contains(placement.id)
                    ? .move(id: id, folder: placement.id, into: place.folder, to: placement.index)
                    : .move(id: id, workspace: placement.id, into: place.folder, to: placement.index)
            }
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

        guard let view = catalog.machines[machine]?.view else {
            return ([], [])
        }

        let picked = Set(ids)
        let sources = workspaces.filter { $0.id != target && $0.catalog != nil && catalogMachine(of: $0) == machine }
        var moving: [(session: String, panes: Int)] = []
        var taken: [Workspace.ID] = []

        for source in sources {
            // A split moves whole: one `move`, of its earliest session, which the agent
            // takes the other panes along with, right after it.
            let entries = source.entries.filter { entry in entry.panes.contains(where: picked.contains) }
            let sessions = entries.compactMap { entry in source.session(of: entry.id).map { (session: $0, panes: entry.panes.count) } }

            if !sessions.isEmpty {
                moving += sessions
                taken.append(source.id)
            }
        }

        var place = view.sessions(in: ref.workspace).count
        var requests: [(Int) -> CatalogRequest] = []

        for moved in moving {
            let index = place

            requests.append { CatalogRequest.move(id: $0, workspace: ref.workspace, session: moved.session, to: index) }
            place += moved.panes
        }

        return (askForChanges(requests, on: machine), taken)
    }
}
