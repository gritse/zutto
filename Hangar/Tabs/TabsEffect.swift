//
//  TabsEffect.swift
//  Hangar
//

/// Side effects the tabs reducer asks for: every tab is backed by a terminal session.
nonisolated enum TabsEffect: Equatable, Sendable {
    case startSession(WorkspaceTab.ID)
    case endSession(WorkspaceTab.ID)

    /// Find out whether the tab's shell is running something, before closing the tab.
    case checkRunningProcess(WorkspaceTab.ID)

    /// Find out whether any of these tabs' shells is running something, before closing
    /// all of them around the tab that is kept.
    case checkRunningProcesses([WorkspaceTab.ID], keeping: WorkspaceTab.ID)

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

    /// Search the tab's terminal for the text and go to a match: select it and scroll
    /// it into view. The answer comes back as `searchMatched`.
    case search(WorkspaceTab.ID, text: String, isCaseSensitive: Bool, SearchDirection)

    /// Forget the search in the tab's terminal and take the selection off its match.
    case clearSearch(WorkspaceTab.ID)

    /// Find out what is selected in the tab's terminal, to search for it.
    case readSelection(WorkspaceTab.ID)

    /// Give keyboard focus to the tab's terminal.
    case focusTerminal(WorkspaceTab.ID)

    /// Clear the screen and the scrollback of the tab's terminal.
    case clearScreen(WorkspaceTab.ID)

    /// Say in the tab's terminal that its shell ended right after it started, with this
    /// exit code when there is one.
    case showExitMessage(WorkspaceTab.ID, code: Int32?)
}
