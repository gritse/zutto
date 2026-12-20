//
//  WorkspacesState+CatalogMoving.swift
//  Zutto
//

import ZuttoRelay

// What the person moves of a catalog's: its workspaces among themselves, and tabs to
// another of its workspaces. Asked and shown as every change to a catalog is
// (`WorkspacesState+CatalogEditing`).

nonisolated extension WorkspacesState {
    /// Asks for workspaces of a catalog to be moved before another of it, or after
    /// the last with `nil`, keeping the order they had among themselves, among the
    /// workspaces of one folder, or the loose ones with `nil`: each `move`'s index is
    /// among those, which keep the folder they are in.
    mutating func askToMoveCatalogWorkspaces(
        _ ids: [Workspace.ID],
        before target: Workspace.ID?,
        on machine: CatalogMachine,
        inFolder folder: String?
    ) -> [WorkspacesEffect] {
        guard let view = catalog.machines[machine]?.view else {
            return []
        }

        let moving = ids.compactMap { workspaces[id: $0]?.catalog?.workspace }
        let anchor = target.flatMap { workspaces[id: $0]?.catalog?.workspace }
        let moves = CatalogEditing.moves(of: moving, before: anchor, in: view.workspaces(in: folder).map(\.id))

        let requests = moves.map { move in
            { (id: Int) in CatalogRequest.move(id: id, workspace: move.id, to: move.index) }
        }

        return askForChanges(requests, on: machine)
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
