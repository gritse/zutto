//
//  WorkspacesAction.swift
//  Hangar
//

/// Everything that can change the state of a window.
nonisolated enum WorkspacesAction: Equatable, Sendable {
    // MARK: Window

    /// The window came on screen. A window with no workspaces gets its first one.
    case windowAppeared

    /// The window is gone, and everything running in it has to end.
    case windowClosed

    /// The system switched between the light and the dark appearance, or the window
    /// just learned which one is in use.
    case appearanceChanged(isDark: Bool)

    /// The settings for the current appearance were read.
    case configLoaded(Config)

    // MARK: Workspaces

    case addWorkspace
    case closeWorkspace(Workspace.ID)
    case selectWorkspace(Workspace.ID?)

    /// Moves workspaces in front of another one, or to the end when `before` is `nil`.
    case moveWorkspaces([Workspace.ID], before: Workspace.ID?)

    // MARK: Tabs

    /// An action on the tabs of one workspace.
    case tabs(TabsAction, in: Workspace.ID)

    /// Adds a tab to the selected workspace. Without a selected workspace, adds a workspace.
    case newTab

    /// Closes the selected tab of the selected workspace. When there is no tab to close,
    /// closes the window.
    case closeTabOrWindow
}
