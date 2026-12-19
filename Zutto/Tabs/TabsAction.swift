//
//  TabsAction.swift
//  Zutto
//

/// Everything that can change the tabs of one workspace.
nonisolated enum TabsAction: Equatable, Sendable {
    /// The person asked for a new tab. It starts where the shell of the selected tab
    /// is, which is asked first. Without a selected tab it starts in the home directory.
    case newTab

    /// The answer to "where is the selected tab's shell?": a tab is added that starts
    /// there, or in the home directory when the shell could not tell.
    case newTabDirectoryChecked(String?)

    /// The person did something to one tab, in the tab strip: selected it, named it,
    /// or asked to close it or the tabs around it.
    case tab(WorkspaceTab.ID, TabAction)

    /// Selects the tab at a position in the strip, counted from 1. A position past the
    /// last tab selects nothing.
    case goToTab(Int)

    case selectLastTab

    /// Selects the tab after or before the selected one, wrapping around at the ends.
    case selectNextTab
    case selectPreviousTab

    /// Moves tabs in front of another one, or to the end when `before` is `nil`.
    case moveTabs([WorkspaceTab.ID], before: WorkspaceTab.ID?)

    /// The tab's terminal reported something: a new title, a command that was entered
    /// and where the shell is after it, the program running in it, that it has a fresh
    /// view or none, or that the shell ended. A shell that ends closes its tab, unless
    /// it ended right after it started: then the tab stays, so that what the shell
    /// printed can be read.
    ///
    /// A workspace whose last tab goes away closes with it, if the settings say so:
    /// the workspaces reducer sees to that.
    case terminal(WorkspaceTab.ID, TerminalEvent)

    /// The answer to "which Claude Code session runs in the tab?". It is kept with the
    /// tab while Claude Code still runs there.
    case claudeSessionFound(WorkspaceTab.ID, ClaudeSession)

    /// The answer to "can the session this tab came back with be resumed?". A session
    /// that holds no conversation cannot, and Claude Code is started anew in its place.
    case claudeSessionChecked(WorkspaceTab.ID, canResume: Bool)

    /// Gives keyboard focus to the terminal of the selected tab.
    case focusTerminal

    /// Focuses another pane of the focused tab's split, before or after it in the
    /// layout's order, going round at its ends.
    case selectPane(PaneFocus)

    /// A divider of a split is being dragged: the panes follow it, and nothing is
    /// asked of the agent yet.
    case resizeSplit(SplitResize)

    /// The drag of a divider ended: the split is asked for with the ratio it came to.
    case resizeSplitEnded

    /// Clears the screen and the scrollback of the selected tab's terminal.
    case clearScreen

    // MARK: Search

    /// Something happened to the search of one tab: the person typed in its find bar,
    /// chose a find command, or its terminal answered. A find bar that closes gives the
    /// keyboard back to the tab's terminal.
    case search(SearchAction, in: WorkspaceTab.ID)
}
