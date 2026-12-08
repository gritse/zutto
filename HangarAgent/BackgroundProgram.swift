//
//  BackgroundProgram.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

/// Hangar Agent's program: it does what its mode says, and exits with the status that
/// came of it.
///
/// Nothing here, and nothing it calls, imports AppKit or SwiftUI, and no application
/// object is ever made: the process stays one the system does not list among the apps.
///
/// What it does is `async`, and belongs to the main actor. So it runs in a task, and
/// the main thread runs the run loop that task is served by, as the main thread of
/// `hangar-session` does.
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
            return await SessionProcess.run(arguments: arguments, program: thisProgram, log: .ofTheSession)

        case .daemon(let socket, let catalog, let agent):
            return await daemon(socket: socket, catalog: catalog, agent: agent ?? agentNumber)

        case .usage:
            SessionProcess.say(ProgramMode.usageText)

            return EX_USAGE
        }
    }

    /// This program as a session's program, or `nil` when it does not know where it
    /// is.
    private static var thisProgram: SessionProgram? {
        Bundle.main.executablePath.map(DaemonProgram.session(executable:))
    }

    /// This copy's build number (`CFBundleVersion`), or 0 when it has none.
    private static var agentNumber: Int {
        (Bundle.main.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String).flatMap { Int($0) } ?? 0
    }

    /// Becomes the daemon, on the socket that was named, keeping the catalog in the
    /// folder that was named, or on this copy's socket, keeping its build's catalog.
    private static func daemon(socket: String?, catalog: String?, agent: Int) async -> Int32 {
        let log = SessionLog.ofTheDaemon

        guard let program = thisProgram else {
            log.error("The daemon does not know where its program is, and cannot start sessions")

            return EX_SOFTWARE
        }

        // Read before anything else: which build this copy is decides its socket.
        let build = ProgramBuild(bundle: Bundle.main.bundlePath)

        if let path = socket {
            let place = catalog.map(CatalogPlace.init(folder:))

            return await SessionDaemon.run(socket: path, program: program, build: build, catalog: place, agent: agent, log: log)
        }

        guard let build else {
            log.error("The daemon cannot read its own build from \(Bundle.main.bundlePath), and so not its socket")

            return SessionDaemon.Status.noBuild
        }

        let path = DaemonSocket.path(of: .ofThisApp, agent: build)

        return await SessionDaemon.run(socket: path, program: program, build: build, catalog: CatalogPlace(of: .ofThisApp), agent: agent, log: log)
    }
}
