//
//  Workspace+CatalogMirror.swift
//  Hangar
//

import Foundation
import HangarRelay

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
            var tab = old.moved(to: id)

            tab.name = session.name

            // A tab that was never attached has no session to move.
            if old.relay?.phase != .unattached {
                effects.append(.tabs(.moveSession(old.id, to: id)))
            }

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
    static func selection(among tabs: [WorkspaceTab], before: [WorkspaceTab], selected: WorkspaceTab.ID?) -> WorkspaceTab.ID? {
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
