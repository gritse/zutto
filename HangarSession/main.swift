//
//  main.swift
//  hangar-session
//

import Darwin
import os

// `hangar-session` holds the shell of one tab on the relay, in a process of its own
// inside Hangar.app. Everything it does is `SessionProcess`, in
// `Hangar/Terminal/Relay/Process/`, where tests reach it. Here is only what a program
// has and a test has not: its arguments, its log and its exit.
//
// The log is the system's: a program the app starts has no terminal to print to. A
// line carries reasons and numbers, never what was typed or printed, and says whether
// something went wrong or merely happened.

let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Session")

let log = SessionLog { [logger] level, line in
    switch level {
    case .notice:
        logger.notice("\(line, privacy: .public)")

    case .error:
        logger.error("\(line, privacy: .public)")
    }
}

let status = await SessionProcess.run(arguments: CommandLine.arguments, log: log)

exit(status)
