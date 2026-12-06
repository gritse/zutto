//
//  HangarMain.swift
//  Hangar
//

import Darwin
import SwiftUI

/// Where Hangar's program starts. It is the app and nothing else: the daemon and the
/// sessions on this Mac are Hangar Agent's (`DaemonProgram`).
///
/// An older Hangar was its own daemon and the program of its sessions, started with
/// `daemon` or `session` first, and the system may still start this program so: the
/// launch agent an older Hangar registered names the app's program, which an update
/// replaced with this one. Such a start must not become the app, which the system
/// would take for a second Hangar: it exits at once, with success, after which the
/// agent is not started again.
///
/// It is not `async`: the app's own loop has to be the one the main thread runs, and
/// a main function that waits would run it inside a job of the main queue, in which
/// nothing else that belongs to the main actor could run again.
@main
enum HangarMain {
    /// The first words of an older Hangar's modes.
    static let formerModes: Set<String> = ["daemon", "session", "agent"]

    static func main() {
        let arguments = CommandLine.arguments

        guard arguments.count < 2 || !formerModes.contains(arguments[1]) else {
            exit(EXIT_SUCCESS)
        }

        HangarApp.main()
    }
}
