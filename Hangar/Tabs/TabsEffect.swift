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

    /// Find out which directory the tab's shell is in, to start a new tab there.
    case checkDirectoryForNewTab(WorkspaceTab.ID)

    /// Give keyboard focus to the tab's terminal.
    case focusTerminal(WorkspaceTab.ID)

    /// Clear the screen and the scrollback of the tab's terminal.
    case clearScreen(WorkspaceTab.ID)

    /// Say in the tab's terminal that its shell ended right after it started, with this
    /// exit code when there is one.
    case showExitMessage(WorkspaceTab.ID, code: Int32?)
}
