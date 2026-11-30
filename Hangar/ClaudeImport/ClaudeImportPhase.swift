//
//  ClaudeImportPhase.swift
//  Hangar
//

/// Where the import sheet is with the list of running Claude Code sessions.
nonisolated enum ClaudeImportPhase: Equatable, Sendable {
    /// Claude Code is being asked.
    case loading

    /// The list is there. It may be empty.
    case loaded

    /// Claude Code could not be asked. The message says why.
    case failed(message: String)
}
