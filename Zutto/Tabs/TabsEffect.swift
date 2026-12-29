//
//  TabsEffect.swift
//  Zutto
//

/// Side effects the tabs reducer asks for: every tab is backed by a terminal session.
nonisolated enum TabsEffect: Equatable, Sendable {
    /// Start the tab's shell on this Mac, running the way the state says the tab's
    /// does. A catalog's tab is never started by the window: its agent starts its
    /// session.
    case startSession(WorkspaceTab.ID, TabShellKind)
    case endSession(WorkspaceTab.ID)

    /// Connect the tab to the session it ran in before: at the last launch, or
    /// before its connection was given up. The terminal reports `attached` once the
    /// session has painted a view for the tab, or `sessionLost` when the session is
    /// gone or could not be asked for.
    ///
    /// - Parameter on: Where the session is: on this Mac, or on a machine, whose
    ///   catalog's socket the window then has the tab attach to
    ///   (`WorkspacesState.attachingOnMachines`).
    case rejoinSession(WorkspaceTab.ID, SessionID, on: SessionPlace)

    /// Have the tab's next connection to its session take it from whatever window
    /// shows it: the person's Take Back. Comes before that connection's
    /// `rejoinSession`.
    case takeBack(WorkspaceTab.ID)

    /// Connect a tab of a machine in the list to its session's holder there, by the
    /// socket its agent told, `nil` when it told none: what the window makes of a
    /// `rejoinSession` on a machine (`WorkspacesState.attachingOnMachines`).
    case attachSession(WorkspaceTab.ID, socket: String?, on: RemoteMachine)

    /// End this session on this Mac, which the tab ran in, by its process and
    /// without speaking to it, shell included. It is for a session nobody can tell
    /// otherwise: one the tab that closes cannot speak to, and one the app leaves for
    /// good when it quits and keeps no layout to find it by. A catalog's session is
    /// its agent's to end.
    case endSessionNow(WorkspaceTab.ID, SessionID)

    /// Let go of the tab's session without ending its shell, and release its
    /// terminal view. The tab stays: it is connected again later, or started anew.
    case letGoOfSession(WorkspaceTab.ID)

    /// The tab moved to another workspace, under a new id. Its session keeps running and
    /// reports with the new id from now on; what was on its way for the old id is dropped.
    /// The workspaces reducer reads it too, to know the moved tab by its new id.
    case moveSession(WorkspaceTab.ID, to: WorkspaceTab.ID)

    /// Attach a tab of a catalog to its session again a moment from now: its holder
    /// did not listen yet. The tab is asked to reconnect then.
    case reattachLater(WorkspaceTab.ID)

    /// Take no more typing in the tab's terminal, with a beep for each key, until its
    /// session is let go of or `takeTyping`: its connection is gone, or may be, and what is typed
    /// would be lost or reach the shell late (`TabRelayPhase.reconnecting`).
    case refuseTyping(WorkspaceTab.ID)

    /// Take typing in the tab's terminal again: its connection was there all along.
    case takeTyping(WorkspaceTab.ID)

    /// Find out which directory the tab's shell is in, to start a new tab there.
    case checkDirectoryForNewTab(WorkspaceTab.ID)

    /// Find out which Claude Code session runs in the tab, a moment from now: Claude
    /// Code lists a session about a second after it starts or changes.
    ///
    /// - Parameter known: The session the tab has now, so that only another one is
    ///   reported back.
    case findClaudeSession(WorkspaceTab.ID, known: ClaudeSession?)

    /// Find out whether the session the tab came back with can be resumed, before
    /// entering the command that brings it back.
    case checkClaudeSession(WorkspaceTab.ID, ClaudeSession)

    /// Enter a command in the tab's shell, once the shell shows its first prompt.
    case enterCommand(WorkspaceTab.ID, String)

    /// What the search of a tab asks of that tab's terminal.
    case search(SearchEffect, in: WorkspaceTab.ID)

    /// Give keyboard focus to the tab's terminal.
    case focusTerminal(WorkspaceTab.ID)

    /// Clear the screen and the scrollback of the tab's terminal.
    case clearScreen(WorkspaceTab.ID)

    /// Open the context menu of the tab's terminal.
    case showContextMenu(WorkspaceTab.ID)

    /// Say in the tab's terminal that its shell ended right after it started, with this
    /// exit code when there is one.
    case showExitMessage(WorkspaceTab.ID, code: Int32?)

    /// Give the tab's terminal a fresh view, painted from its headless terminal. The
    /// terminal reports `attached` once the view shows the tab.
    case attachTerminal(WorkspaceTab.ID)

    /// Leave the tab's terminal without a view. It reports `detached` once it is so.
    case detachTerminal(WorkspaceTab.ID)
}
