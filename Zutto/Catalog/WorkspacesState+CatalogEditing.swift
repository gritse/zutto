//
//  WorkspacesState+CatalogEditing.swift
//  Zutto
//

import ZuttoRelay

// What the person changes of a catalog's workspaces and tabs that are there: a name,
// an icon, a colour, an order (and a tab's workspace, `WorkspacesState+CatalogMoving`). Each change is asked of the agent
// and shown at once as a new tab is (`WorkspacesState+CatalogAsking`): laid over the
// catalog, and the window's workspaces made what the mirror makes of it, so that it
// shows exactly as the agent's event will. A change that leaves the catalog as it is
// is not asked, so that it cannot undo another window's. A change the agent refuses
// has the window subscribe again from 0, whose snapshot settles it. Nothing is asked
// of an agent that is not `ready`: the mirror puts back what the catalog shows.

nonisolated extension WorkspacesState {
    /// Asks for a catalog's workspace to be named, or for its icon or colour to
    /// change. A `set` names only what the person changed, so that a symbol this
    /// Zutto does not know, from a newer one, is kept when the colour changes.
    mutating func askToChangeCatalogWorkspace(_ id: Workspace.ID, _ change: CatalogWorkspaceChange) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        let request: (Int) -> CatalogRequest

        switch change {
        case .rename(nil):
            request = { .rename(id: $0, workspace: ref.workspace, to: nil) }

        case .rename(let typed?):
            guard let name = CatalogEditing.name(typed) else {
                return []
            }

            request = { .rename(id: $0, workspace: ref.workspace, to: name) }

        case .icon(let symbol):
            request = { .set(id: $0, workspace: ref.workspace, icon: symbol) }

        case .color(let color?):
            request = { .set(id: $0, workspace: ref.workspace, color: color) }

        case .color(nil):
            request = { .set(id: $0, workspace: ref.workspace, clear: [CatalogRequest.colorField]) }

        case .resetLook:
            request = { .set(id: $0, workspace: ref.workspace, clear: [CatalogRequest.iconField, CatalogRequest.colorField]) }
        }

        return askForChanges([request], on: machine)
    }

    /// Asks for what the person asked of a catalog's tabs, which the tabs' reducer
    /// handed back: a new tab, a tab's name, or a new order of the strip.
    mutating func askForCatalogTabChange(_ change: CatalogTabChange, in id: Workspace.ID) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        switch change {
        case .newTab(let directory):
            return askForCatalogTab(in: id, directory: directory)

        case .rename(let tab, let typed):
            guard let session = Self.catalogSession(of: tab, in: workspace) else {
                return []
            }

            guard let typed else {
                return askForChanges([{ .rename(id: $0, workspace: ref.workspace, session: session, to: nil) }], on: machine)
            }

            guard let name = CatalogEditing.name(typed) else {
                return []
            }

            return askForChanges([{ .rename(id: $0, workspace: ref.workspace, session: session, to: name) }], on: machine)

        case .move(let ids, let target):
            guard let view = catalog.machines[machine]?.view else {
                return []
            }

            let moving = ids.compactMap { Self.catalogSession(of: $0, in: workspace) }
            let anchor = target.flatMap { Self.catalogSession(of: $0, in: workspace) }
            let moves = CatalogEditing.moves(of: moving, before: anchor, in: view.sessions(in: ref.workspace).map(\.id))

            let requests = moves.map { move in
                { (id: Int) in CatalogRequest.move(id: id, workspace: ref.workspace, session: move.id, to: move.index) }
            }

            return askForChanges(requests, on: machine)

        case .newPane(let tab, let direction, let directory):
            return askForPane(beside: tab, direction: direction, directory: directory)

        case .arrange(let arrangement):
            return askToArrange(arrangement)
        }
    }

    /// Asks for changes, in order, shows them and returns the effects that send them.
    /// A change that leaves the catalog as it shows it is not asked, nor are changes
    /// that together leave it so.
    mutating func askForChanges(_ requests: [(Int) -> CatalogRequest], on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard var known = catalog.machines[machine], known.phase == .ready, let view = known.view else {
            return mirrorCatalog(of: machine)
        }

        var changed = view
        var changing: [(Int) -> CatalogRequest] = []

        for request in requests where !changed.apply(request(0), socketFolder: "").events.isEmpty {
            changing.append(request)
        }

        guard changed.workspaces != view.workspaces || changed.sessions != view.sessions || changed.splits != view.splits
            || changed.folders != view.folders else {
            return mirrorCatalog(of: machine)
        }

        let asked = changing.map { known.ask($0) }

        catalog.machines[machine] = known

        return asked.map { .catalog(.send(machine, $0)) } + mirrorCatalog(of: machine)
    }

    /// The catalog's id of the session of one of a workspace's tabs.
    private static func catalogSession(of tab: WorkspaceTab.ID, in workspace: Workspace) -> String? {
        guard tab.workspace == workspace.id else {
            return nil
        }

        return workspace.tabs[id: tab]?.relay?.session?.name
    }
}
