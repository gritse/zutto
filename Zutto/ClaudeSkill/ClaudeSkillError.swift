//
//  ClaudeSkillError.swift
//  Zutto
//

import Foundation

/// Why the skill could not be written.
nonisolated enum ClaudeSkillError: Error, Equatable, Sendable {
    /// The skill's folder or file could not be written, with the system's words.
    case notWritten(path: String, reason: String)

    /// The error in words, for the alert and the log.
    var message: String {
        switch self {
        case .notWritten(let path, let reason):
            String(localized: "The skill could not be written to \(path): \(reason)")
        }
    }
}
