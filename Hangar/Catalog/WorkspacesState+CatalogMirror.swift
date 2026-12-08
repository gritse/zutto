//
//  WorkspacesState+CatalogMirror.swift
//  Hangar
//

import Foundation
import HangarRelay

nonisolated extension WorkspacesState {
    /// Whether this Mac's workspaces come from its agent's catalog: the window began
    /// to mirror it, which it does with `experimental-relay`.
    var usesCatalogOnThisMac: Bool {
        catalog.machines[.thisMac] != nil
    }

    /// The catalog whose workspace this is, or `nil` for one the window keeps itself.
    func catalogMachine(of workspace: Workspace) -> CatalogMachine? {
        workspace.catalog != nil && workspace.machine == nil ? .thisMac : nil
    }

    /// Makes the window's workspaces of a machine what its catalog shows, in one step:
    /// each workspace of the catalog, in its order, with its sessions as its tabs, in
    /// theirs. What the window has of them is kept, matched by the catalog's ids: a
    /// workspace keeps its id and its selected tab, a tab its id, its terminal and
    /// what it knows, and a tab whose session moved to another workspace moves along
    /// with its session. A new session is a tab that is not attached yet (`unattached`):
    /// it is, once it is shown. A tab whose session is gone lets go of it; the agent
    /// ends it. The window's selection moves to a neighbour when its workspace went.
    ///
    /// Nothing is done before the layout of the last launch was brought back: the
    /// ids of the workspaces it brings are the window's to hand out first.
    ///
    /// - Returns: The effects that move and let go of the tabs' sessions.
    mutating func mirrorCatalog(of machine: CatalogMachine) -> [WorkspacesEffect] {
        guard layoutPhase != .idle, let known = catalog.machines[machine], let view = known.view, let build = known.build else {
            return []
        }

        let old = workspaces.filter { catalogMachine(of: $0) == machine }
        var oldTabs: [String: WorkspaceTab] = [:]

        for tab in old.flatMap(\.tabs) {
            if let session = tab.relay?.session {
                oldTabs[session.name] = tab
            }
        }

        var effects: [WorkspacesEffect] = []
        var kept: Set<WorkspaceTab.ID> = []
        var mirrored: [Workspace] = []

        for entry in view.workspaces {
            var workspace = old.first { $0.catalog?.workspace == entry.id } ?? newWorkspace(mirroring: entry)
            let before = workspace.tabs
            var tabs: [WorkspaceTab] = []

            workspace.number = entry.number
            workspace.name = entry.name
            workspace.icon = entry.icon.flatMap(WorkspaceIconChoice.init(symbol:))
            workspace.color = entry.color.flatMap(WorkspaceColor.init(rawValue:))

            for session in view.sessions(in: entry.id) {
                guard let tab = mirroredTab(of: session, from: oldTabs[session.id], in: &workspace, build: build, effects: &effects) else {
                    continue
                }

                tabs.append(tab)

                if let known = oldTabs[session.id] {
                    kept.insert(known.id)
                }
            }

            workspace.selectedTab = selection(among: tabs, before: before, selected: workspace.selectedTab)
            workspace.tabs = tabs
            mirrored.append(workspace)
        }

        for tab in old.flatMap(\.tabs) where !kept.contains(tab.id) {
            effects.append(.tabs(.letGoOfSession(tab.id)))
        }

        var inSight = shownWorkspaces

        for workspace in old where mirrored[id: workspace.id] == nil {
            selection = inSight.remove(id: workspace.id, selection: selection)
        }

        workspaces = mirrored + workspaces.filter { catalogMachine(of: $0) != machine }

        return effects
    }

    /// A workspace of the window for one of the catalog, under the next id.
    private mutating func newWorkspace(mirroring entry: CatalogWorkspace) -> Workspace {
        createdCount += 1

        return Workspace(id: createdCount, number: entry.number, machine: nil, catalog: CatalogRef(workspace: entry.id))
    }

    /// The tab of a session in a workspace: the one the window had, under a new id
    /// when it was in another workspace, or a new one. `nil` for a session whose id is
    /// no UUID, which no socket of the window's could be named by.
    private func mirroredTab(
        of session: CatalogSession,
        from old: WorkspaceTab?,
        in workspace: inout Workspace,
        build: SessionBuild,
        effects: inout [WorkspacesEffect]
    ) -> WorkspaceTab? {
        if var tab = old, tab.id.workspace == workspace.id {
            tab.name = session.name

            return tab
        }

        workspace.createdTabCount += 1

        let id = WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount)

        if let old {
            var tab = old.moved(to: id)

            tab.name = session.name
            effects.append(.tabs(.moveSession(old.id, to: id)))

            return tab
        }

        guard let uuid = UUID(uuidString: session.id) else {
            return nil
        }

        return WorkspaceTab(
            id: id,
            name: session.name,
            directory: session.directory,
            relay: TabRelay(session: SessionID(build: build, uuid: uuid), phase: .unattached)
        )
    }

    /// The tab a workspace has selected once its tabs are these: the one it had, a
    /// neighbour of it when it went, or the first.
    private func selection(among tabs: [WorkspaceTab], before: [WorkspaceTab], selected: WorkspaceTab.ID?) -> WorkspaceTab.ID? {
        var remaining = before
        var selected = selected

        for tab in before where tabs[id: tab.id] == nil {
            selected = remaining.remove(id: tab.id, selection: selected)
        }

        guard let selected, tabs[id: selected] != nil else {
            return tabs.first?.id
        }

        return selected
    }
}
