//
//  WorkspacesAction.swift
//  Zutto
//

import ZuttoRelay

/// Everything that can change the state of a window.
nonisolated enum WorkspacesAction: Equatable, Sendable {
    // MARK: Window

    /// The window came on screen. The first time, it asks for the remote machines the
    /// person listed and for the layout saved by the last launch, and has a look at
    /// where Zutto's daemon stands. With `window-width` and `window-height` in the
    /// config, read by then, it has the window take that size.
    case windowAppeared

    /// The window took the size the config gives it.
    case windowSized

    /// A divider of the selected workspace's split is being dragged: the panes
    /// follow it, and nothing is asked of the agent yet.
    case splitResized(split: String, path: [SplitBranch], ratio: Double)

    /// The drag of a divider ended: the split is asked for with the ratio it came to.
    case splitResizeEnded

    /// The person started or stopped working in the window: it, or the app, came to
    /// the front or went behind another. Coming back, it looks at the daemon again:
    /// the person may come from System Settings, where they turn it on and off.
    case windowActivityChanged(isActive: Bool)

    /// The person put away the alert that machines in the list need this version of
    /// Zutto.
    case agentUpdateNoticeDismissed

    /// The window became the key window, the one that takes the keyboard, or stopped
    /// being it, as AppKit says: a sheet or an alert of it, or another window, took the
    /// keyboard (`WindowKeyWatch`). SwiftUI's popover leaves it key.
    case windowKeyChanged(isKey: Bool)

    /// The window went to the Dock, or came back from it.
    case windowMinimized(Bool)

    /// The window is covered whole, or some of it can be seen again.
    case windowCovered(Bool)

    /// A window that is neither this one nor the settings, as About Zutto, took the
    /// keyboard, or the one that had it is closing (`OtherWindowWatch`).
    case otherWindowInFront(Bool)

    /// The person asked to close it.
    case otherWindowCloseRequested

    /// The app is about to quit. The layout is saved one last time, at once, and from
    /// then on nothing is, so that whatever still closes on the way out is not forgotten.
    case appWillQuit

    /// The person chose "End All Sessions and Quit…": every session of this Mac is
    /// ended, with the agent and what starts it, once they said yes to a question
    /// (`WorkspacesState+EndingEverything`).
    case endEverythingRequested

    /// The person chose "Restart Sessions From Before the Update…": this Mac's
    /// sessions whose holders run the Zutto Agent from before an update are started
    /// again under the one that runs now, once they said yes to a question
    /// (`WorkspacesState+CatalogRenewing`).
    case renewSessionsRequested

    // MARK: Saved layout

    /// Something happened to the layout that is kept between launches: it was read, a
    /// save is due, or a save was made.
    case layout(LayoutAction)

    // MARK: Settings

    /// Something happened to the settings: the appearance changed, the person asked to
    /// read them again, or they were read.
    case config(ConfigAction)

    /// The settings were applied, and a terminal is styled with these colors in the
    /// appearance the app shows: this Mac's agent and those of the Macs in the list
    /// are told them when they are other ones.
    case colorsApplied(WindowColors)

    /// Something happened to the offer to copy the person's Ghostty settings, which is
    /// made once, when the window first appears.
    case ghosttyImport(GhosttyImportAction)

    /// Something happened to the import of Claude Code sessions that run elsewhere.
    case claudeImport(ClaudeImportAction)

    /// Something happened to configuring Zutto through Claude Code: its offer, the
    /// skill, the tab.
    case claudeSkill(ClaudeSkillAction)

    // MARK: Remote machines

    /// The list of remote machines was read, or could not be.
    case remotes(RemotesAction)

    // MARK: Recent directories

    /// The recent directories were read, or the person was in one for long enough, chose
    /// one or cleared the list.
    case recentDirectories(RecentDirectoriesAction)

    /// What a look at whether somebody is at this Mac came to. The agents are told it, and no
    /// view shows it.
    case presence(PresenceAction)

    // MARK: Background sessions

    /// Something happened to what the window knows of Zutto's daemon: it was found
    /// out whether it can be used.
    case daemon(DaemonAction)

    /// Something happened to a machine's catalog: the agent was connected to or not
    /// reached, told an event or answered a request.
    case catalog(CatalogAction)

    /// A tab whose holder did not listen a moment ago, or whose connection went, is to
    /// attach again now (`TabReattaching`).
    case reattachDue(WorkspaceTab.ID)

    /// Something that happened to the images pasted into a tab on another machine.
    case imagePaste(ImagePasteAction)

    /// A program in a tab asked to read or write the clipboard, or the person answered.
    case clipboard(ClipboardAction)

    /// The person asked for a look for a new version, or the updater said whether one
    /// can be asked for.
    case updates(UpdatesAction)

    /// The person opened, used or closed the settings window, or a change they made in it
    /// was written.
    case settings(SettingsAction)

    // MARK: Workspaces

    /// The person asked for a workspace that names no machine (⌘N, a "+" without one):
    /// on the selected workspace's machine and in its folder, or on this Mac without a
    /// selection, in the selected tab's directory with
    /// `workspace-inherit-working-directory`. One on a machine they named, this Mac too,
    /// is asked for as what is done to that machine: `machine(_, .newWorkspace)`.
    case addWorkspace

    /// The directory the shell of a tab on this Mac is in was looked up for a new
    /// workspace, which starts there, in the directory the tab is known to be in with
    /// `nil`, or at home without one.
    case newWorkspaceDirectoryChecked(String?, of: WorkspaceTab.ID)

    case selectWorkspace(Workspace.ID?)

    /// Selects the workspace after or before the selected one, wrapping around at the ends.
    case selectNextWorkspace
    case selectPreviousWorkspace

    /// The person dropped workspaces or folders, dragged in the sidebar, at another place
    /// of it: into a folder, out of one, or among what is beside them. Each keeps its
    /// machine, so one that is dragged into another machine's group stays where it is,
    /// and nothing goes to a place that is gone by then. In This Mac's group of the old
    /// view, which has no folders, its workspaces change their order.
    case sidebarItemsMoved([SidebarRowID], to: SidebarPlace)

    /// The person did something to one workspace, in its row of the sidebar: named it,
    /// gave it an icon or a colour, or asked to close it.
    case workspace(Workspace.ID, WorkspaceAction)

    /// The person did something to one machine, on its header in the sidebar or from
    /// a menu that lists the machines: asked for a workspace on it, to try its tabs
    /// again, or to log in to it, or collapsed or expanded its group. A workspace on
    /// this Mac is asked for here too, by its header. Nothing happens for a machine
    /// that is not offered by then, one that is switched off or gone from the list,
    /// and there is nothing to try again or to log in to on this Mac. A group is
    /// collapsed and expanded whatever its machine is.
    case machine(SidebarSection.ID, MachineHeaderAction)

    /// The person did something to one folder, on its row in the sidebar: collapsed
    /// it or expanded it. A folder that is gone by then is left alone.
    case folder(WorkspaceFolder.ID, FolderAction)

    /// The person named the new folder the question that is up asked for, and chose
    /// Create. An empty name is the default one. The question goes, and the keyboard
    /// goes back to the terminal in front. With no question up, as after a second
    /// Create, it does nothing.
    case newFolderNamed(String)

    /// The question for a new folder's name went without Create: nothing is made.
    case newFolderCancelled

    // MARK: Sidebar

    /// Hides the sidebar when it shows, and shows it when it is hidden.
    case toggleSidebar

    /// The sidebar was hidden or shown by the person, with the toolbar button or by dragging.
    case setSidebarHidden(Bool)

    /// The person dismissed the note that this Mac's workspaces of the old view are
    /// kept aside.
    case setAsideNoteDismissed

    // MARK: Tabs

    /// An action on the tabs of one workspace.
    case tabs(TabsAction, in: Workspace.ID)

    // MARK: Closing with something still running

    /// Something happened to the closing of the window, or to quitting: a request, the
    /// answer about what still runs, or the person's answer to the question.
    case closing(ClosingAction)
}
