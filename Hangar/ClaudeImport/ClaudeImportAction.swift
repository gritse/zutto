//
//  ClaudeImportAction.swift
//  Hangar
//

/// Everything that can happen to the import of Claude Code sessions that run elsewhere.
nonisolated enum ClaudeImportAction: Equatable, Sendable {
    /// The person chose "Import Claude Code Sessions…". The sheet opens and Claude Code
    /// is asked which sessions run.
    case requested

    /// The answer for the sheet that is open.
    ///
    /// - Parameter ownProcesses: The processes in the foreground of Hangar's own tabs.
    ///   A session one of them runs is in Hangar already, and is left out.
    case listed([RunningClaudeSession], ownProcesses: Set<Int32>)

    /// Claude Code could not be asked.
    case listFailed(message: String)

    /// The answer on the first launch, which was asked for without a sheet. With at
    /// least one session that is not in Hangar, the sheet opens.
    case firstLaunchListed([RunningClaudeSession], ownProcesses: Set<Int32>)

    /// The person ticked a session, or took its tick away.
    case setTicked(RunningClaudeSession.ID, Bool)

    /// The person chose "Import": each ticked session gets a workspace of its own,
    /// after the existing ones, with one tab that starts in the session's folder and
    /// resumes the session. The first of them is selected.
    case confirmed

    /// The person closed the sheet without importing.
    case cancelled
}
