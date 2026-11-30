//
//  ClaudeSessionError.swift
//  Hangar
//

import Foundation

/// What can go wrong when Claude Code is asked which sessions it runs.
nonisolated enum ClaudeSessionError: Error, Equatable {
    /// Claude Code could not be run, or did not answer.
    case couldNotRun(reason: String)

    /// The `claude` program was found in none of the places it is looked for.
    case notInstalled

    /// What Claude Code printed is not the list of sessions it prints today.
    case unreadable

    /// The failure in words, for the log and for the import sheet.
    var message: String {
        switch self {
        case .couldNotRun(let reason): String(localized: "Claude Code could not be asked for its sessions: \(reason)")
        case .notInstalled: String(localized: "Claude Code was not found on this Mac.")
        case .unreadable: String(localized: "The list of sessions Claude Code printed could not be read.")
        }
    }
}
