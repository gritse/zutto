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
// of an agent that is not `ready`: the mirror puts back what the catalog shows. Which
// requests a name and a move are, and which of them change nothing, is the catalog's
// to say (`MachineCatalog+Changes`); a workspace's look is worded here.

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
        case .rename(let typed):
            let requests = MachineCatalog.renaming(workspace: ref.workspace, to: typed)

            guard !requests.isEmpty else {
                return []
            }

            return askForChanges(requests, on: machine)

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

            let requests = MachineCatalog.renaming(session: session, in: ref.workspace, to: typed)

            guard !requests.isEmpty else {
                return []
            }

            return askForChanges(requests, on: machine)

        case .move(let ids, let target):
            guard let known = catalog.machines[machine], known.view != nil else {
                return []
            }

            let moving = ids.compactMap { Self.catalogSession(of: $0, in: workspace) }
            let anchor = target.flatMap { Self.catalogSession(of: $0, in: workspace) }

            return askForChanges(known.moving(sessions: moving, before: anchor, in: ref.workspace), on: machine)

        case .newPane(let tab, let direction, let directory):
            return askForPane(beside: tab, direction: direction, directory: directory)

        case .arrange(let arrangement):
            return askToArrange(arrangement)
        }
    }

    /// Asks a machine's catalog for changes, in order (`MachineCatalog.askForChanges`,
    /// which leaves out what changes nothing), shows them and returns the effects that
    /// send them. Nothing is asked of an agent that is not `ready`: the mirror puts
    /// back what the catalog shows.
    mutating func askForChanges(_ requests: [(Int) -> CatalogRequest], on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard var known = catalog.machines[machine], known.phase == .ready else {
            return mirrorCatalog(of: machine)
        }

        let asked = known.askForChanges(requests)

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
