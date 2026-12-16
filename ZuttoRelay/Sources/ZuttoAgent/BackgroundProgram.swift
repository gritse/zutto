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
    /// entry of the library: the program's `main.swift` calls it.
    public static func run(arguments: [String]) -> Never {
        run(ProgramMode(arguments: arguments))
    }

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

        case .daemon(let socket, let catalog, let agent, let holderShell):
            return await daemon(socket: socket, catalog: catalog, agent: agent, holderShell: holderShell)

        case .connect(let socket, let catalog):
            return await connect(socket: socket, catalog: catalog)

        case .attach(let socket):
            guard isatty(STDIN_FILENO) == 0, isatty(STDOUT_FILENO) == 0 else {
                SessionProcess.say(AgentBridge.usage(of: DaemonProgram.linkName))

                return SessionExitStatus.usage
            }

            // The session's own `connect`, by the name of the link.
            return await SessionProcess.run(arguments: [DaemonProgram.attachWord, "connect", socket], program: nil, log: .ofTheSession)

        case .usage:
            SessionProcess.say(ProgramMode.usageText)

            return EX_USAGE
        }
    }

    /// Passes bytes between the standard input and output and the agent's socket:
    /// the one named, or the one of the build of the copy this program is, which it
    /// finds by its own path, with the link it may have been started through
    /// followed (`Bundle.main` is the link's folder then).
    private static func connect(socket: String?, catalog: String?) async -> Int32 {
        if let socket, let catalog {
            return await AgentBridge.connect(to: socket, lock: CatalogPlace(folder: catalog).lock, name: DaemonProgram.linkName, log: .ofTheSession)
        }

        guard let build = StableLink.buildOfThisProgram else {
            SessionProcess.say("\(DaemonProgram.linkName): the program's bundle cannot be read through \(StableLink.thisProgram ?? "its path"), and so not which Zutto's agent to connect to\n")

            return SessionExitStatus.systemFailure
        }

        let path = AgentSocket.path(of: build)

        return await AgentBridge.connect(to: path, lock: CatalogPlace(of: build).lock, name: DaemonProgram.linkName, log: .ofTheSession)
    }

    /// This program as a session's program, or `nil` when it does not know where it
    /// is.
    private static var thisProgram: SessionProgram? {
        Bundle.main.executablePath.map(DaemonProgram.session(executable:))
    }

    /// Where this copy stands against another that keeps the catalog
    /// (`AgentOrder`): its build number, or the one a test has it say, and when its
    /// folder was made. Without a number it cannot be ordered: that is an error, and
    /// it never takes the catalog from another.
    private static func order(saying agent: Int?, log: SessionLog) -> AgentOrder? {
        let bundle = Bundle.main.bundlePath
        let installed = AgentOrder.installed((bundle as NSString).deletingLastPathComponent) ?? 0

        guard let number = agent ?? AgentOrder.number(ofBundle: bundle) else {
            log.error("The agent's build number (CFBundleVersion) in \(bundle) cannot be read: it never takes the catalog from another agent")

            return nil
        }

        return AgentOrder(number: number, installed: installed)
    }

    /// Becomes the daemon, on the socket that was named, keeping the catalog in the
    /// folder that was named, or on this copy's socket, keeping its build's catalog.
    private static func daemon(socket: String?, catalog: String?, agent: Int?, holderShell: String?) async -> Int32 {
        let log = SessionLog.ofTheDaemon
        let order = order(saying: agent, log: log)

        guard let program = thisProgram else {
            log.error("The daemon does not know where its program is, and cannot start sessions")

            return EX_SOFTWARE
        }

        // Read before anything else: which build this copy is decides its socket.
        let build = ProgramBuild(bundle: Bundle.main.bundlePath)

        if let path = socket {
            let place = catalog.map(CatalogPlace.init(folder:))

            return await SessionDaemon.run(socket: path, program: program, build: build, catalog: place, order: order, holderShell: holderShell, log: log)
        }

        guard let build else {
            log.error("The daemon cannot read its own build from \(Bundle.main.bundlePath), and so not its socket")

            return SessionDaemon.Status.noBuild
        }

        let path = DaemonSocket.path(of: .ofThisApp, agent: build)

        return await SessionDaemon.run(
            socket: path,
            program: program,
            build: build,
            catalog: CatalogPlace(of: .ofThisApp),
            order: order,
            link: StableLink.path(of: .ofThisApp),
            loginJob: LoginJob.ofCopy(bundle: Bundle.main.bundlePath, build: build, of: .ofThisApp),
            log: log
        )
    }
}
