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
            return await SessionProcess.run(arguments: arguments, program: .thisApp, log: .ofTheSession)

        case .daemon(let socket):
            return await daemon(socket: socket)

        case .agent(let command):
            return await agent(command)

        case .usage:
            SessionProcess.say(ProgramMode.usageText)

            return EX_USAGE
        }
    }

    /// Becomes the daemon, on the socket that was named or on this build's.
    private static func daemon(socket: String?) async -> Int32 {
        let log = SessionLog.ofTheDaemon

        guard let program = SessionProgram.thisApp else {
            log.error("The daemon does not know where Hangar's program is, and cannot start sessions")

            return EX_SOFTWARE
        }

        // Read before anything else: later the file at the path can be another build's.
        let build = ProgramBuild(executable: program.executable)
        let path = socket ?? DaemonSocket.path(of: SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier))

        return await SessionDaemon.run(socket: path, program: program, build: build, log: log)
    }

    /// Asks the system about this build's launch agent, or takes the agent away
    /// from it, and prints what came of it.
    private static func agent(_ command: ProgramMode.AgentCommand) async -> Int32 {
        guard let label = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier).agentLabel else {
            return EX_SOFTWARE
        }

        let agent = SystemSessionAgent(label: label)

        switch command {
        case .status:
            break

        case .unregister:
            do throws(SessionAgentError) {
                try await agent.unregister()
            } catch {
                SessionProcess.say("Hangar agent: \(label) could not be unregistered: \(error.message)\n")

                return EX_UNAVAILABLE
            }
        }

        answer("\(label): \(agent.status.words)\n")

        return EXIT_SUCCESS
    }

    /// Says what whoever started the program asked for, on standard output.
    private static func answer(_ text: String) {
        try? FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
    }
}
