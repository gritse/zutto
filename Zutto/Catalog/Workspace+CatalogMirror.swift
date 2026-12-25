//
//  Workspace+CatalogMirror.swift
//  Zutto
//

import Foundation
import ZuttoRelay

// The tabs of a catalog's workspace as the window mirrors them
// (`WorkspacesState+CatalogMirror.swift`).

nonisolated extension Workspace {
    /// The tab of a session in a workspace: the one the window had, under a new id
    /// when it was in another workspace, or a new one. `nil` for a session whose id is
    /// no UUID, which no socket of the window's could be named by.
    static func mirroredTab(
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
            return moved(old, to: id, named: session.name, effects: &effects)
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

    /// A tab whose session moved to another workspace, under its id there. Its find
    /// bar closes, as when a tab is dragged to another workspace. A tab that was
    /// never attached has no session to move, and one still attaching starts again
    /// as not attached, under its new id: the attaching it waited for was the old
    /// id's. An attached one takes its session along.
    private static func moved(_ old: WorkspaceTab, to id: WorkspaceTab.ID, named name: String?, effects: inout [WorkspacesEffect]) -> WorkspaceTab {
        var tab = old.moved(to: id)

        tab.name = name
        effects += searchReduce(search: &tab.search, action: .end).map { .tabs(.search($0, in: old.id)) }

        switch old.relay?.phase {
        case .unattached, nil:
            break

        // What it lets go of is the old id's.
        case .rejoining:
            let asked = tab.relay?.attachment.putAway() ?? []

            effects += old.effects(of: asked, on: nil).map(WorkspacesEffect.tabs)

        case .attached, .detached, .reconnecting, .lost:
            effects.append(.tabs(.moveSession(old.id, to: id)))
        }

        return tab
    }

    /// The tab a workspace has selected once its tabs are these: the one it had, the
    /// one it had before when it went (of `recent`, the most recent first), else a
    /// neighbour of it, or the first.
    static func selection(
        among tabs: [WorkspaceTab],
        before: [WorkspaceTab],
        selected: WorkspaceTab.ID?,
        recent: [WorkspaceTab.ID]
    ) -> WorkspaceTab.ID? {
        var remaining = before
        var selected = selected

        for tab in before where tabs[id: tab.id] == nil {
            selected = remaining.remove(id: tab.id, selection: selected, recent: recent)
        }

        guard let selected, tabs[id: selected] != nil else {
            return tabs.first?.id
        }

        return selected
    }
}
