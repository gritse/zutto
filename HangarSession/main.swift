//
//  main.swift
//  hangar-session
//

import Foundation
import HangarRelay

// `hangar-session` holds the shell of one tab in a session, in a process of its own
// that outlives the app. Everything it does is `SessionProcess`, in
// the library's `Process/`, where tests reach it. Here is only what a program
// has and a test has not: its arguments, where it is, its log and its exit.
//
// The log is the system's (`SessionLog+Program.swift`): a session has no terminal to
// print to, and its standard output goes nowhere.
//
// Where the program is, is asked once, here: `start` starts a second copy of it. A
// session never starts itself again, and loads nothing from the app later: after an
// update of the app its own file is gone.
//
// This is the tool, asked with the command alone. On a Mac the sessions of the app's
// tabs are Hangar Agent's program (`SessionProgram`).

let status = await SessionProcess.run(
    arguments: CommandLine.arguments,
    program: Bundle.main.executablePath.map { SessionProgram.tool(at: $0) },
    log: .ofTheProgram
)

exit(status)
