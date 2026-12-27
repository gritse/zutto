//
//  WorkspaceDraft.swift
//  Zutto
//

import ZuttoEngine

/// A workspace's name, icon and colour while the person changes them.
struct WorkspaceDraft: Equatable {
    /// Empty for the name a workspace has by itself.
    var name: String

    /// `nil` for the icon it has by itself, and the colour likewise.
    var icon: String?
    var color: WorkspaceColor?

    init(_ workspace: Workspace) {
        name = workspace.name ?? ""
        icon = workspace.icon
        color = workspace.color
    }

    /// Asks for what differs from how the workspace was when the person began, so that
    /// what another Zutto changed meanwhile stays.
    func save(over old: WorkspaceDraft, of workspace: Workspace.ID, in store: ZuttoStore) {
        if name != old.name {
            store.rename(workspace, to: name)
        }

        if icon != old.icon {
            store.setIcon(icon, of: workspace)
        }

        if color != old.color {
            store.setColor(color, of: workspace)
        }
    }
}
