//
//  WorkspacesState+CatalogMirror.swift
//  Zutto
//

import Foundation
import ZuttoRelay

nonisolated extension WorkspacesState {
    /// Makes the window's workspaces of a machine what its catalog shows, in one step:
    /// each workspace of the catalog, in the order the sidebar lists them (the loose
    /// ones, then each folder's: `listedWorkspaces`), with its sessions as its tabs, in
    /// theirs, and the machine's folders what the catalog has. A folder that went is
    /// no longer collapsed. What the window has of them is kept, matched by the catalog's ids: a
    /// workspace keeps its id and its selected tab, a tab its id, its terminal and
    /// what it knows, and a tab whose session moved to another workspace moves along
    /// with its session, a split's panes with theirs (`Workspace.splits`). A new session is a tab that is not attached yet (`unattached`):
    /// it is, once it is shown. A tab whose session is gone lets go of it; the agent
    /// ends it. The window's selection returns to the one before, or moves to a neighbour,
    /// when its workspace went.
    ///
    /// Nothing is done before the layout of the last launch was brought back: the
    /// ids of the workspaces it brings are the window's to hand out first, and it says
    /// which workspace and tabs were selected and what the person had seen, which the
    /// first mirror of a machine takes (`takeSavedView`).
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
        var moves: [(old: WorkspaceTab.ID, new: WorkspaceTab.ID)] = []
        var mirrored: [Workspace] = []

        for entry in view.listedWorkspaces {
            var workspace = old.first { $0.catalog?.workspace == entry.id } ?? newWorkspace(mirroring: entry, on: machine)
            let before = workspace.tabs
            var tabs: [WorkspaceTab] = []

            workspace.number = entry.number
            workspace.name = entry.name
            workspace.icon = entry.icon.flatMap(WorkspaceIconChoice.init(symbol:))
            workspace.color = entry.color.flatMap(WorkspaceColor.init(rawValue:))
            workspace.folder = view.shownFolder(of: entry)

            for session in view.sessions(in: entry.id) {
                guard let tab = Workspace.mirroredTab(of: session, from: oldTabs[session.id], in: &workspace, build: build, effects: &effects) else {
                    continue
                }

                tabs.append(tab)

                if let known = oldTabs[session.id] {
                    kept.insert(known.id)

                    // A tab that was never attached moves with no `moveSession` to tell it.
                    if known.id != tab.id {
                        moves.append((known.id, tab.id))
                    }
                }
            }

            // A pane that went leaves the focus to another pane of its split first.
            workspace.selectedTab = Workspace.selection(
                among: tabs,
                before: before,
                selected: workspace.selectedTab,
                recent: workspace.recentTabs(goingFrom: workspace.selectedTab)
            )
            workspace.tabs = tabs
            workspace.splits = Workspace.shownSplits(view.splits, among: tabs)
            mirrored.append(workspace)
        }

        for tab in old.flatMap(\.tabs) where !kept.contains(tab.id) {
            effects.append(.tabs(.letGoOfSession(tab.id)))
        }

        var inSight = shownWorkspaces

        for workspace in old where mirrored[id: workspace.id] == nil {
            selection = inSight.remove(id: workspace.id, selection: selection, recent: recentWorkspaces.ids)
        }

        workspaces = mirrored + workspaces.filter { catalogMachine(of: $0) != machine }
        renameInHistories(moves)
        mirrorFolders(of: view, on: machine)

        takeSavedView(of: machine)

        return effects
    }

    /// A workspace of the window for one of the catalog, under the next id, on the
    /// catalog's machine.
    private mutating func newWorkspace(mirroring entry: CatalogWorkspace, on machine: CatalogMachine) -> Workspace {
        createdCount += 1

        return Workspace(id: createdCount, number: entry.number, machine: machine.remoteName, catalog: CatalogRef(workspace: entry.id))
    }
}
