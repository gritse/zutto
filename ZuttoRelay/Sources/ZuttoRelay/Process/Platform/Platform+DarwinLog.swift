//
//  Platform+DarwinLog.swift
//  Zutto
//

#if canImport(Darwin)

import os

// The system's log on macOS, for the programs of Zutto's that run without a window.

nonisolated extension Platform {
    /// A log that writes to the system's, under the app's subsystem and a category:
    /// read with Console, or
    /// `log show --predicate 'subsystem == "com.secfolder.Zutto" && category == "Daemon"'`.
    static func systemLog(category: String) -> SessionLog {
        let logger = Logger(subsystem: "com.secfolder.Zutto", category: category)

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

#endif
