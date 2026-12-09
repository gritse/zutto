//
//  ClaudeImportAction.swift
//  Hangar
//

/// Everything that can happen to the import of Claude Code sessions that run elsewhere.
nonisolated enum ClaudeImportAction: Equatable, Sendable {
    /// The person chose "Import Claude Code Sessions…". The sheet opens and Claude Code
    /// is asked which sessions run.
    case requested

    /// The window came up for the first time ever. Claude Code is asked without a
    /// sheet, which opens only if a session runs that is not in Hangar.
    case firstLaunch

    /// The answer: every session that runs. For the sheet that is open it is the list
    /// to choose from. On the first launch it opens the sheet, unless it has no session
    /// that is not in Hangar.
    ///
    /// - Parameter ownProcesses: The processes in the foreground of Hangar's own tabs.
    ///   A session one of them runs is in Hangar already, and is left out.
    case listed([RunningClaudeSession], ownProcesses: Set<Int32>)

    /// Claude Code could not be asked. The sheet says so. On the first launch, when
    /// nobody asked, nothing is shown.
    case listFailed(message: String)

    /// The person ticked a session, or took its tick away.
    case setTicked(RunningClaudeSession.ID, Bool)

    /// The person chose "Import". The sheet closes, and the window gives each ticked
    /// session a workspace of its own, after the existing ones, with one tab that
    /// starts in the session's folder and resumes the session. The first of them is
    /// selected.
    case confirmed

    /// The first launch's offer was not made in time, as this Mac's agent did not
    /// answer soon after the launch: it is not made any more (`expireOffer`).
    case offerExpired

    /// The person closed the sheet without importing. If Claude Code is still being
    /// asked, the question is ended.
    case cancelled
}
