//
//  SessionLog+App.swift
//  Hangar
//

import Darwin
import os
import HangarRelay

// The log the app hands its end of a connection to a session: the app's own, with the
// process the connection leads to, so that a line can be told from another tab's.

extension SessionLog {
    /// A log that writes to the app's, and names the process a line is about.
    nonisolated static func app(_ logger: Logger, process pid: pid_t) -> SessionLog {
        SessionLog { level, line in
            switch level {
            case .notice:
                logger.notice("\(line, privacy: .public) (process \(pid))")

            case .error:
                logger.error("\(line, privacy: .public) (process \(pid))")
            }
        }
    }
}
