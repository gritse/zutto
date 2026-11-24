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

    /// The person named the workspace. An empty name, or its default title, turns it
    /// back into an unnamed workspace.
    case renameWorkspace(Workspace.ID, String)

    // MARK: Tabs

    /// An action on the tabs of one workspace.
    case tabs(TabsAction, in: Workspace.ID)

    /// Adds a tab to the selected workspace. Without a selected workspace, adds a workspace.
    case newTab

    /// Gives keyboard focus to the terminal of the selected tab in the selected workspace,
    /// for example after a rename field went away.
    case focusTerminal

    /// Asks to close the selected tab of the selected workspace, like its close button.
    /// When there is no tab to close, closes the window.
    case closeTabOrWindow

    // MARK: Closing with something still running

    /// The person asked to close the workspace. If one of its tabs is running a process,
    /// that is confirmed first.
    case requestCloseWorkspace(Workspace.ID)

    /// The person asked to close the window. If one of its tabs is running a process,
    /// that is confirmed first.
    case requestCloseWindow

    /// The answer to "what is still running in this?": the names of the processes, or
    /// none when every shell in the target is idle.
    case runningProcessesChecked(target: CloseTarget, processNames: [String])

    /// The person confirmed closing what was asked about.
    case confirmClose

    /// The person decided to keep what was asked about.
    case cancelClose
}
