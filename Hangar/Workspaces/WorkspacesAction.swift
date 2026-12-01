//
//  WorkspacesAction.swift
//  Hangar
//

/// Everything that can change the state of a window.
nonisolated enum WorkspacesAction: Equatable, Sendable {
    // MARK: Window

    /// The window came on screen. The first time, it asks for the layout saved by the last launch.
    case windowAppeared

    /// The person started or stopped working in the window: it, or the app, came to
    /// the front or went behind another.
    case windowActivityChanged(isActive: Bool)

    /// The app is about to quit. The layout is saved one last time, at once, and from
    /// then on nothing is, so that whatever still closes on the way out is not forgotten.
    case appWillQuit

    // MARK: Saved layout

    /// Something happened to the layout that is kept between launches: it was read, a
    /// save is due, or a save was made.
    case layout(LayoutAction)

    // MARK: Settings

    /// The system switched between the light and the dark appearance, or the window
    /// just learned which one is in use.
    case appearanceChanged(isDark: Bool)

    /// The settings for the current appearance were read.
    case configLoaded(Config)

    /// The person asked to read the settings again, after changing the config file.
    case reloadConfig

    /// Something happened to the offer to copy the person's Ghostty settings, which is
    /// made once, when the window first appears.
    case ghosttyImport(GhosttyImportAction)

    /// Something happened to the import of Claude Code sessions that run elsewhere.
    case claudeImport(ClaudeImportAction)

    // MARK: Workspaces

    case addWorkspace
    case selectWorkspace(Workspace.ID?)

    /// Selects the workspace after or before the selected one, wrapping around at the ends.
    case selectNextWorkspace
    case selectPreviousWorkspace

    /// Moves workspaces in front of another one, or to the end when `before` is `nil`.
    case moveWorkspaces([Workspace.ID], before: Workspace.ID?)

    /// The person did something to one workspace, in its row of the sidebar: named it,
    /// gave it an icon or a colour, or asked to close it.
    case workspace(Workspace.ID, WorkspaceAction)

    // MARK: Sidebar

    /// Hides the sidebar when it shows, and shows it when it is hidden.
    case toggleSidebar

    /// The sidebar was hidden or shown by the person, with the toolbar button or by dragging.
    case setSidebarHidden(Bool)

    // MARK: Tabs

    /// An action on the tabs of one workspace.
    case tabs(TabsAction, in: Workspace.ID)

    // MARK: Closing with something still running

    /// Something happened to the closing of the window, or to quitting: a request, the
    /// answer about what still runs, or the person's answer to the question.
    case closing(ClosingAction)
}
