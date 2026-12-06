//
//  SessionLog+System.swift
//  Hangar
//

import os

// The log of a program of Hangar's that runs without a window, the daemon and a
// session's: the system's, under the app's subsystem, as `hangar-session` writes its
// own. A line carries reasons and numbers, never what was typed or printed, nor the
// environment.
//
// Read with Console, or
// `log show --predicate 'subsystem == "com.secfolder.Hangar" && category == "Daemon"'`
// (or `"Session"`).

public nonisolated extension SessionLog {
    /// The log of a session's program.
    static let ofTheSession = SessionLog.system(category: "Session")

    /// The log of the daemon, and of the app's connections to it.
    static let ofTheDaemon = SessionLog.system(category: "Daemon")

    /// A log that writes to the system's under the app's subsystem.
    static func system(category: String) -> SessionLog {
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
