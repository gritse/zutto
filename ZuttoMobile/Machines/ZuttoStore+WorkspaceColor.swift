//
//  ZuttoStore+WorkspaceColor.swift
//  Zutto
//

import ZuttoEngine

extension ZuttoStore {
    /// The colour of a workspace, for a control to bind to.
    subscript(colorOf workspace: Workspace.ID) -> WorkspaceColor? {
        get { self.workspace(workspace)?.color }
        set { setColor(newValue, of: workspace) }
    }
}
