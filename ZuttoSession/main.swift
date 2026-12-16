//
//  main.swift
//  zutto-session
//

import Foundation
import ZuttoAgent

// `zutto-session` holds the shell of one tab in a session, in a process of its own
// that outlives the app. Everything it does is `SessionProcess`, in
// the library's `Process/`, where tests reach it, and, for the words of Zutto Agent
// on a socket of its own (`daemon --socket`, `connect --socket`, `attach`), the
// agent's library. Here is only what a program has and a test has not: its arguments
// and its exit. Where it is, and its log, are the system's (`Platform`).
//
// A session never starts itself again, and loads nothing from the app later. A
// second process of the program, as `start` starts, is started from the file this
// one runs, which on Linux is still there after an update replaced it.
//
// This is the tool, asked with the command alone. On a Mac the sessions of the app's
// tabs are Zutto Agent's program (`SessionProgram`).

let status = await AgentProgram.statusOfTheTool(arguments: CommandLine.arguments)

exit(status)
