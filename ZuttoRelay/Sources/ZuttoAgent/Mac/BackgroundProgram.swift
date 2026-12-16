//
//  BackgroundProgram.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// Zutto Agent's program: it does what its mode says, and exits with the status that
/// came of it.
///
/// Nothing here, and nothing it calls, imports AppKit or SwiftUI, and no application
/// object is ever made: the process stays one the system does not list among the apps.
///
/// What it does is `async`, and belongs to the main actor. So it runs in a task, and
/// the main thread runs the run loop that task is served by, as the main thread of
/// `zutto-session` does.
public enum BackgroundProgram {
    /// Does what the program's arguments say, and exits. It does not return. The one
    /// entry of the library on a Mac: Zutto Agent's `main.swift` calls it.
    public static func run(arguments: [String]) -> Never {
        let mode = ProgramMode(arguments: arguments)

        Task {
            exit(await AgentProgram.status(of: mode, system: .ofThisApp))
        }

        CFRunLoopRun()

        // The run loop does not return while the task runs. Should it ever, the
        // main queue is served this way instead.
        dispatchMain()
    }
}
