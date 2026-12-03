//
//  SessionLaunchError.swift
//  Hangar
//

import Darwin
import Foundation

/// Why no session process could be started for a tab.
nonisolated enum SessionLaunchError: Error, Equatable {
    /// `hangar-session` is not where the app keeps it.
    case missingExecutable

    /// The pipes to the process could not be made, with the system's `errno`.
    case pipes(errno: Int32)

    /// The process could not be started, for this reason.
    case spawn(reason: String)

    /// The failure in words, for the log and for what the tab says in its terminal:
    /// it ends the sentence "This tab's session could not be started: …".
    var message: String {
        switch self {
        case .missingExecutable:
            String(localized: "The program hangar-session is missing from the app.")

        case .pipes(let code):
            String(localized: "No pipe could be made (\(String(cString: strerror(code)))).")

        case .spawn(let reason):
            reason
        }
    }
}
