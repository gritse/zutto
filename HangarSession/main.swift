//
//  main.swift
//  hangar-session
//

import Darwin
import Foundation
import os

// `hangar-session` holds the shell of one tab in a session, in a process of its own
// that outlives the app. Everything it does is `SessionProcess`, in
// `Hangar/Terminal/Relay/Process/`, where tests reach it. Here is only what a program
// has and a test has not: its arguments, where it is, its log and its exit.
//
// The log is the system's: a session has no terminal to print to, and its standard
// output goes nowhere. A line carries reasons and numbers, never what was typed or
// printed, and says whether something went wrong or merely happened.
//
// Where the program is, is asked once, here: `start` starts a second copy of it. A
// session never starts itself again, and loads nothing from the app later: after an
// update of the app its own file is gone.

let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Session")

let log = SessionLog { [logger] level, line in
    switch level {
    case .notice:
        logger.notice("\(line, privacy: .public)")

    case .error:
        logger.error("\(line, privacy: .public)")
    }
}

let status = await SessionProcess.run(
    arguments: CommandLine.arguments,
    executable: Bundle.main.executablePath,
    log: log
)

exit(status)
