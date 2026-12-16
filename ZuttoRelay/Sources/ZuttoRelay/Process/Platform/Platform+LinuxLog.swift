//
//  Platform+LinuxLog.swift
//  Zutto
//

#if os(Linux)

import Foundation

// The system's log on Linux, for `zutto-session` in whatever it runs as.

nonisolated extension Platform {
    /// A log that writes to the system's, under the program's name with its process
    /// id: read with `journalctl -t zutto-session`. The category is not kept apart
    /// there. The same line goes to standard error when that is a terminal, which
    /// shows it to whoever runs the program by hand. Not otherwise: what `connect`
    /// writes to standard error travels back through `ssh` to whoever asked, and is
    /// for what went wrong with the command.
    static func systemLog(category: String) -> SessionLog {
        let isWatched = opened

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
    }

    /// Opens the system's log for the program, once, and says whether standard error
    /// is a terminal.
    private static let opened: Bool = {
        // Dispatch writes to the system's log too, under this program's name: a
        // line for every thread it starts whose priority it may not raise, which
        // an ordinary user's never may ("Failed to set thread priority for worker
        // thread", four lines in ten of a session's log when this was built). It
        // is told to keep quiet before it has started a thread, unless whoever
        // runs the program says otherwise.
        setenv("LIBDISPATCH_LOG", "NO", 0)

        // The system keeps the name by its address, so it is never freed.
        openlog(strdup(programName), LOG_PID, LOG_USER)

        return isatty(STDERR_FILENO) != 0
    }()

    private static let programName = "zutto-session"
}

#endif
