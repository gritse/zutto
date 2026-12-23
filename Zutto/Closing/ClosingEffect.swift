//
//  ClosingEffect.swift
//  Zutto
//

/// Side effects of closing and quitting.
nonisolated enum ClosingEffect: Equatable, Sendable {
    /// Find out which of these tabs' shells are running something, before closing the
    /// target: a tab or several, a workspace, or the app. The answer comes back as
    /// `runningProcessesChecked`.
    ///
    /// - Parameters:
    ///   - unseen: Those of the tabs that cannot be looked into: a catalog's tab not
    ///     connected to its session, which is taken to run a program.
    ///   - known: What runs in front of the tabs whose agent says so, a catalog's, by
    ///     the program's name or `nil` for a shell at its prompt: taken as it is,
    ///     whether the tab is connected or not.
    case checkRunningProcesses(
        CloseTarget,
        tabs: [WorkspaceTab.ID],
        unseen: [WorkspaceTab.ID] = [],
        known: [WorkspaceTab.ID: String?] = [:]
    )

    /// Put the question in front of the person: close this although something is
    /// running? The answer comes back as `confirmed` or `cancelled`.
    case ask(CloseConfirmation)

    /// Take the open question away: what it was about is gone, or no longer matters.
    case withdrawQuestion

    /// Ask the app to quit. The request comes back as `quitRequested`, which asks first
    /// if something is still running.
    case quit

    /// Tell the app, which asked whether it may quit and is waiting, whether it does.
    case answerQuit(Bool)

    /// Close the window in front, which is neither Zutto's own nor the settings.
    case closeOtherWindow
}
