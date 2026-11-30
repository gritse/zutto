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

    /// The app was asked to quit, by the person or by the system. With something still
    /// running, the person is asked first, unless the Mac is shutting down, restarting or
    /// logging the person out: then the app quits without a question.
    ///
    /// What the app answers is in the state right after: `quitReply`.
    case quitRequested(isSystemShutdown: Bool)

    /// The app is about to quit. The layout is saved one last time, at once, and from
    /// then on nothing is, so that whatever still closes on the way out is not forgotten.
    case appWillQuit

    // MARK: Saved layout

    /// The saved layout was read. Its workspaces and tabs come back, each tab with a
    /// fresh shell. With nothing saved, the window gets its first workspace.
    case layoutLoaded(SavedLayout?)

    /// The saved layout could not be read. The window starts with its first workspace.
    case layoutLoadFailed(message: String)

    /// There is a saved layout that this launch must leave alone. The window starts with
    /// its first workspace and saves nothing, so the layout is still there the next time.
    case layoutLeftAlone(message: String)

    /// A change to the layout could not be saved.
    case layoutSaveFailed(message: String)

    /// The layout was saved. A failure before it is over.
    case layoutSaved

    /// The wait after the last change to the layout is over: it is time to save. The
    /// save starts with the question where every shell is.
    case layoutSaveDue

    /// The answer to "where is every shell?", asked before each save: the directory of
    /// each tab whose shell could tell. The layout is saved with them.
    case directoriesChecked([WorkspaceTab.ID: String])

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
    case closeWorkspace(Workspace.ID)
    case selectWorkspace(Workspace.ID?)

    /// Selects the workspace after or before the selected one, wrapping around at the ends.
    case selectNextWorkspace
    case selectPreviousWorkspace

    /// Moves workspaces in front of another one, or to the end when `before` is `nil`.
    case moveWorkspaces([Workspace.ID], before: Workspace.ID?)

    /// The person named the workspace. An empty name turns it back into an unnamed
    /// workspace, which is called after its first tab.
    case renameWorkspace(Workspace.ID, String)

    /// The person chose an icon for the workspace.
    case setWorkspaceIcon(Workspace.ID, WorkspaceIconChoice)

    /// The person chose a colour for the workspace's icon, or with `nil` the sidebar's own.
    case setWorkspaceColor(Workspace.ID, WorkspaceColor?)

    /// The person gave the workspace back its default icon: the terminal, in the
    /// sidebar's own colour.
    case resetWorkspaceIcon(Workspace.ID)

    // MARK: Sidebar

    /// Hides the sidebar when it shows, and shows it when it is hidden.
    case toggleSidebar

    /// The sidebar was hidden or shown by the person, with the toolbar button or by dragging.
    case setSidebarHidden(Bool)

    // MARK: Tabs

    /// An action on the tabs of one workspace.
    case tabs(TabsAction, in: Workspace.ID)

    /// An action on the tabs of the selected workspace, for a command that does not
    /// name one. Without a selected workspace it does nothing.
    case tabsOfSelectedWorkspace(TabsAction)

    /// Adds a tab to the selected workspace, starting where its selected tab's shell is.
    /// Without a selected workspace, adds a workspace.
    case newTab

    /// Gives keyboard focus to the terminal of the selected tab in the selected workspace,
    /// for example after a rename field went away.
    case focusTerminal

    /// Asks to close what is in front, the innermost first: the selected tab of the
    /// selected workspace, like its close button. In a workspace with no tabs, that
    /// workspace. When it is the only workspace, or none is selected, the window, which
    /// quits the app.
    case requestCloseFrontmost

    /// Asks to close every tab of the selected workspace but its selected one, or the
    /// tabs after its selected one, for a command that names no tab. Without a selected
    /// tab they do nothing.
    case requestCloseTabsOtherThanSelected
    case requestCloseTabsAfterSelected

    // MARK: Closing with something still running

    // One question is open at a time. While it is, a request to close anything, or to
    // quit, is ignored.

    /// The person asked to close the workspace. If one of its tabs is running a process,
    /// that is confirmed first.
    case requestCloseWorkspace(Workspace.ID)

    /// The person asked to close the selected workspace, with a command that does not
    /// name one. Without a selected workspace it does nothing.
    case requestCloseSelectedWorkspace

    /// The person asked to close the window, or the window is about to close. Closing
    /// it quits the app, which asks about running processes as it does for any request
    /// to quit. Once the app is quitting, there is nothing left to ask.
    ///
    /// What the window is answered is in the state right after: `windowMayClose`.
    case requestCloseWindow

    /// The answer to "what is still running in this?": the names of the processes, or
    /// none when every shell in the target is idle. With none, the target closes; with
    /// some, the person is asked.
    case runningProcessesChecked(target: CloseTarget, processNames: [String])

    /// The person confirmed closing what was asked about.
    case confirmClose

    /// The person decided to keep what was asked about.
    case cancelClose
}
