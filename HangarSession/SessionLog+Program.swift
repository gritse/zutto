//
//  SessionLog+Program.swift
//  hangar-session
//

import Foundation
import HangarRelay

#if canImport(os)
import os
#endif

// The log of the program itself, which is the system's on each system. A line carries
// reasons and numbers, never what was typed or printed, and says whether something
// went wrong or merely happened.
//
// This is the one place outside the library's `Process/Platform/` that knows which system it
// is on: the session side is handed a log and knows nothing of where it goes.

nonisolated extension SessionLog {
    #if canImport(os)

    /// The system's log on macOS, under the app's subsystem: read with Console, or
    /// `log show --predicate 'subsystem == "com.secfolder.Hangar"'`.
    static let ofTheProgram: SessionLog = {
        let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Session")

        return SessionLog { level, line in
            switch level {
            case .notice:
                logger.notice("\(line, privacy: .public)")

            case .error:
                logger.error("\(line, privacy: .public)")
            }
        }
    }()

    #else

    /// The system's log on Linux, under the program's name with its process id:
    /// read with `journalctl -t hangar-session`. The same line goes to standard
    /// error when that is a terminal, which shows it to whoever runs `serve` by
    /// hand. Not otherwise: what `connect` writes to standard error travels back
    /// through `ssh` to whoever asked, and is for what went wrong with the command.
    static let ofTheProgram: SessionLog = {
        let isWatched = isatty(STDERR_FILENO) != 0

        // Dispatch writes to the system's log too, under this program's name: a
        // line for every thread it starts whose priority it may not raise, which
        // an ordinary user's never may ("Failed to set thread priority for worker
        // thread", four lines in ten of a session's log when this was built). It
        // is told to keep quiet before it has started a thread, unless whoever
        // runs the program says otherwise.
        setenv("LIBDISPATCH_LOG", "NO", 0)

        // The system keeps the name by its address, so it is never freed.
        openlog(strdup(programName), LOG_PID, LOG_USER)

        return SessionLog { level, line in
            let priority = level == .error ? LOG_ERR : LOG_NOTICE

            // The line is handed over as an argument, never as the format: a
            // percent sign in it means nothing.
            line.withCString { text in
                withVaList([text]) { arguments in
                    vsyslog(priority, "%s", arguments)
                }
            }

            if isWatched {
                SessionProcess.say("\(programName)[\(getpid())]: \(line)\n")
            }
        }
    }()

    private static let programName = "hangar-session"

    #endif
}
