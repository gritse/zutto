//
//  SessionLog+Program.swift
//  Hangar
//

import os
import HangarRelay

// The log of Hangar's program when it runs without a window: the system's, under the
// app's subsystem, as `hangar-session` writes its own. A line carries reasons and
// numbers, never what was typed or printed, nor the environment.
//
// Read with Console, or
// `log show --predicate 'subsystem == "com.secfolder.Hangar" && category == "Daemon"'`
// (or `"Session"`).

extension SessionLog {
    /// The log of a session's program.
    nonisolated static let ofTheSession = SessionLog.system(category: "Session")

    /// The log of the daemon, and of the app's connections to it.
    nonisolated static let ofTheDaemon = SessionLog.system(category: "Daemon")

    /// A log that writes to the system's under the app's subsystem.
    nonisolated static func system(category: String) -> SessionLog {
        let logger = Logger(subsystem: "com.secfolder.Hangar", category: category)

        return SessionLog { level, line in
            switch level {
            case .notice:
                logger.notice("\(line, privacy: .public)")

            case .error:
                logger.error("\(line, privacy: .public)")
            }
        }
    }
}
