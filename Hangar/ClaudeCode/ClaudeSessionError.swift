//
//  ClaudeSessionError.swift
//  Hangar
//

/// What can go wrong when Claude Code is asked which sessions it runs.
nonisolated enum ClaudeSessionError: Error, Equatable {
    /// Claude Code could not be run, or did not answer.
    case couldNotRun(reason: String)

    /// What Claude Code printed is not the list of sessions it prints today.
    case unreadable

    /// The failure in words, for the log.
    var message: String {
        switch self {
        case .couldNotRun(let reason): "Claude Code could not be asked for its sessions: \(reason)"
        case .unreadable: "The list of sessions Claude Code printed could not be read."
        }
    }
}
