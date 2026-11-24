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

    /// An action on the tabs of one workspace.
    case tabs(TabsAction, in: Workspace.ID)

    /// Adds a tab to the selected workspace. Without a selected workspace, adds a workspace.
    case newTab

    /// Closes the selected tab of the selected workspace. When there is no tab to close,
    /// closes the window.
    case closeTabOrWindow
}
