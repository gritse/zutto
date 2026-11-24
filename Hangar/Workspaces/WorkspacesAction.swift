//
//  WorkspacesAction.swift
//  Hangar
//

/// Everything that can change a window's workspaces.
nonisolated enum WorkspacesAction: Equatable, Sendable {
    case addWorkspace
    case closeWorkspace(Workspace.ID)
    case selectWorkspace(Workspace.ID?)

    /// Moves workspaces in front of another one, or to the end when `before` is `nil`.
    case moveWorkspaces([Workspace.ID], before: Workspace.ID?)
}
