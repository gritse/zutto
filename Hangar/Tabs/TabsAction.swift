//
//  TabsAction.swift
//  Hangar
//

/// Everything that can change the tabs of one workspace.
nonisolated enum TabsAction: Equatable, Sendable {
    /// Adds a tab whose shell starts in the home directory.
    case addTab

    /// The person asked for a new tab. It starts where the shell of the selected tab
    /// is, which is asked first. Without a selected tab it starts in the home directory.
    case newTab

    /// The answer to "where is the selected tab's shell?": a tab is added that starts
    /// there, or in the home directory when the shell could not tell.
    case newTabDirectoryChecked(String?)

    /// The person asked to close the tab. A tab with a running process is confirmed first.
    case requestCloseTab(WorkspaceTab.ID)

    /// Closes the tab without asking.
    case closeTab(WorkspaceTab.ID)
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

    /// The tab's terminal reported a new title.
    case titleChanged(WorkspaceTab.ID, String)

    /// The tab's shell was found in this directory, shortly after a command was entered.
    case directoryChanged(WorkspaceTab.ID, String)

    /// The person named the tab. An empty name turns it back into an unnamed tab.
    case renameTab(WorkspaceTab.ID, String)

    /// Gives keyboard focus to the terminal of the selected tab.
    case focusTerminal

    /// Clears the screen and the scrollback of the selected tab's terminal.
    case clearScreen
}
