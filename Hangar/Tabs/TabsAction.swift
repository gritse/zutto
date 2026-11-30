//
//  TabsAction.swift
//  Hangar
//

/// Everything that can change the tabs of one workspace.
nonisolated enum TabsAction: Equatable, Sendable {
    /// Adds a tab whose shell starts in `directory`, or in the home directory without one.
    case addTab(directory: String? = nil)

    /// The person asked for a new tab. It starts where the shell of the selected tab
    /// is, which is asked first. Without a selected tab it starts in the home directory.
    case newTab

    /// The answer to "where is the selected tab's shell?": a tab is added that starts
    /// there, or in the home directory when the shell could not tell.
    case newTabDirectoryChecked(String?)

    /// The person asked to close the tab. A tab with a running process is confirmed first.
    case requestCloseTab(WorkspaceTab.ID)

    /// The person asked to close every tab but this one. If one of them is running a
    /// process, that is confirmed first, once for all of them.
    case requestCloseOtherTabs(WorkspaceTab.ID)

    /// The person asked to close the tabs after this one in the strip, confirmed the
    /// same way.
    case requestCloseTabsToTheRight(WorkspaceTab.ID)

    /// Closes the tab without asking.
    case closeTab(WorkspaceTab.ID)

    /// Closes several tabs without asking, and selects the one they were closed around.
    case closeTabs([WorkspaceTab.ID], keeping: WorkspaceTab.ID)
    case selectTab(WorkspaceTab.ID)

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
    /// and where the shell is after it, the program running in it, or that the shell
    /// ended. A shell that ends closes its tab, unless it ended right after it started:
    /// then the tab stays, so that what the shell printed can be read.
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

    /// The person named the tab. An empty name turns it back into an unnamed tab.
    case renameTab(WorkspaceTab.ID, String)

    /// Gives keyboard focus to the terminal of the selected tab.
    case focusTerminal

    /// Clears the screen and the scrollback of the selected tab's terminal.
    case clearScreen

    // MARK: Search

    /// Something happened to the search of one tab: the person typed in its find bar,
    /// or its terminal answered. A find bar that closes gives the keyboard back to the
    /// tab's terminal.
    case search(SearchAction, in: WorkspaceTab.ID)

    /// A search action on the selected tab, for a command that names no tab. Without
    /// a selected tab it does nothing.
    case searchInSelectedTab(SearchAction)

    /// Whether the action is the person asking to close something, which is ignored
    /// while a close question is open.
    ///
    /// Every action is named, so that a new one has to say which it is.
    var isCloseRequest: Bool {
        switch self {
        case .requestCloseTab, .requestCloseOtherTabs, .requestCloseTabsToTheRight:
            true

        case .addTab, .newTab, .newTabDirectoryChecked, .closeTab, .closeTabs, .selectTab, .goToTab, .selectLastTab,
             .selectNextTab, .selectPreviousTab, .moveTabs, .terminal, .claudeSessionFound, .claudeSessionChecked,
             .renameTab, .focusTerminal, .clearScreen, .search, .searchInSelectedTab:
            false
        }
    }
}
