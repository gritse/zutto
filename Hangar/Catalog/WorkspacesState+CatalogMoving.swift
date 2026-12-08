//
//  WorkspacesState+CatalogMoving.swift
//  Hangar
//

import HangarRelay

// What the person moves of a catalog's: its workspaces among themselves, and tabs to
// another of its workspaces. Asked and shown as every change to a catalog is
// (`WorkspacesState+CatalogEditing`).

nonisolated extension WorkspacesState {
    /// Asks for workspaces of a catalog to be moved before another of it, or after
    /// the last with `nil`, keeping the order they had among themselves.
    mutating func askToMoveCatalogWorkspaces(_ ids: [Workspace.ID], before target: Workspace.ID?, on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard let view = catalog.machines[machine]?.view else {
            return []
        }

        let moving = ids.compactMap { workspaces[id: $0]?.catalog?.workspace }
        let anchor = target.flatMap { workspaces[id: $0]?.catalog?.workspace }
        let moves = CatalogEditing.moves(of: moving, before: anchor, in: view.workspaces.map(\.id))

        let requests = moves.map { move in
            { (id: Int) in CatalogRequest.move(id: id, workspace: move.id, to: move.index) }
        }

        return askForChanges(requests, on: machine)
    }

    /// Asks for tabs of a catalog's workspaces to move to the end of another of the
    /// same catalog, from workspace to workspace in the order of the sidebar, and in
    /// the order of the strip within each. The mirror moves them with their sessions,
    /// under new ids. A tab of another machine, or of none, stays where it is.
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
        var moving: [String] = []
        var taken: [Workspace.ID] = []

        for source in sources {
            let sessions = source.tabs.filter { picked.contains($0.id) }.compactMap { $0.relay?.session?.name }

            if !sessions.isEmpty {
                moving += sessions
                taken.append(source.id)
            }
        }

        let end = view.sessions(in: ref.workspace).count

        let requests = moving.enumerated().map { place, session in
            { (id: Int) in CatalogRequest.move(id: id, workspace: ref.workspace, session: session, to: end + place) }
        }

        return (askForChanges(requests, on: machine), taken)
    }
}
