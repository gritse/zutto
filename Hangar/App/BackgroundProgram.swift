//
//  BackgroundProgram.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Hangar's program when it was not started to be the app: it does what its mode says,
/// and exits with the status that came of it.
///
/// Nothing here, and nothing it calls, imports AppKit or SwiftUI, and no application
/// object is ever made: the process stays one the system does not list among the apps.
///
/// What it does is `async`, and belongs to the main actor as everything of the app's
/// does. So it runs in a task, and the main thread runs the run loop that task is
/// served by, as the main thread of `hangar-session` does.
enum BackgroundProgram {
    /// Does what the mode says, and exits. It does not return.
    static func run(_ mode: ProgramMode) -> Never {
        Task {
            exit(await status(of: mode))
        }

        CFRunLoopRun()

        // The run loop does not return while the task runs. Should it ever, the
        // main queue is served this way instead.
        dispatchMain()
    }

    /// Does what the mode says.
    ///
    /// - Returns: The status to exit with.
    private static func status(of mode: ProgramMode) async -> Int32 {
        switch mode {
        case .session(let arguments):
            await SessionProcess.run(arguments: arguments, program: .thisApp, log: .ofTheSession)
        }
    }
}
