//
//  ClaudeImportPhase.swift
//  Hangar
//

/// Where the import is with the list of running Claude Code sessions.
nonisolated enum ClaudeImportPhase: Equatable, Sendable {
    /// Claude Code is being asked on the first launch, before there is a sheet: nobody
    /// asked for the import, so the sheet opens only if there is a session to offer.
    case probing

    /// Claude Code is being asked, for the sheet that is open.
    case loading

    /// The list is there. It may be empty.
    case loaded

    /// Claude Code could not be asked. The message says why.
    case failed(message: String)
}
