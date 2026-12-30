//
//  AgentProgram.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// What the agent's program does with its command line (`ProgramMode`), on the system
/// it runs on (`AgentSystem`): Zutto Agent's on a Mac (`BackgroundProgram`), and
/// `zutto-session`'s, which takes the agent's words on a socket of its own. It runs
/// on the main actor, where the daemon's keeper does.
@MainActor
public enum AgentProgram {
    /// Does what `zutto-session`'s command line asks: a session's words, as before,
    /// or the agent's on a socket of its own.
    ///
    /// - Returns: The status to exit with.
    public static func statusOfTheTool(arguments: [String]) async -> Int32 {
        await status(of: ProgramMode(arguments: arguments, reading: .tool), system: .tool)
    }

    /// Does what the mode says.
    ///
    /// - Returns: The status to exit with.
    static func status(of mode: ProgramMode, system: AgentSystem) async -> Int32 {
        switch mode {
        case .session(let arguments):
            return await SessionProcess.run(arguments: arguments, program: system.program(), log: .ofTheSession)

        case .daemon(let socket, let catalog, let agent, let holderShell, let ready):
            return await daemon(socket: socket, catalog: catalog, agent: agent, holderShell: holderShell, ready: ready, system: system)

        case .connect(let socket?, let catalog?):
            return await AgentBridge.connect(
                to: socket,
                lock: CatalogPlace(folder: catalog).lock,
                name: DaemonProgram.linkName,
                agent: system.agentName,
                log: .ofTheSession
            )

        case .connect:
            guard let ownConnect = system.ownConnect else {
                return usage(of: system)
            }

            return await ownConnect()

        case .attach(let socket):
            guard isatty(STDIN_FILENO) == 0, isatty(STDOUT_FILENO) == 0 else {
                SessionProcess.say(AgentBridge.usage(of: DaemonProgram.linkName))

                return SessionExitStatus.usage
            }

            // The session's own `connect`, by the name of the link.
            return await SessionProcess.run(arguments: [DaemonProgram.attachWord, "connect", socket], program: nil, log: .ofTheSession)

        case .push:
            var input = stat()

            // It is started with a pipe there. By hand it would wait for a message.
            guard fstat(STDIN_FILENO, &input) == 0, input.st_mode & S_IFMT == S_IFIFO else {
                return usage(of: system)
            }

            await PushProgram.run()

        case .version:
            SessionProcess.answer(versionText)

            return EX_OK

        case .usage:
            return usage(of: system)
        }
    }

    /// What `--version` prints: the version and Zutto Agent's build number the
    /// program was built with, or the bundle's.
    static var versionText: String {
        let number = CompiledNumber.agent ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion").flatMap { Int("\($0)") }

        return "\(DaemonProgram.linkName) \(version ?? "unknown"), build \(number.map(String.init) ?? "unknown")\n"
    }

    /// The release the program is of: the one it was built with, or the bundle's. `nil` for
    /// one with neither, as Xcode's `zutto-session`.
    static var version: String? {
        CompiledNumber.version ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// Says how the program is started.
    private static func usage(of system: AgentSystem) -> Int32 {
        SessionProcess.say(ProgramMode.usageText(of: system.reading))

        return EX_USAGE
    }

    /// Becomes the daemon, on the socket that was named, keeping the catalog in the
    /// folder that was named, or on the program's own place.
    private static func daemon(socket: String?, catalog: String?, agent: Int?, holderShell: String?, ready: Int32?, system: AgentSystem) async -> Int32 {
        let log = SessionLog.ofTheDaemon

        guard socket != nil || system.ownDaemon != nil else {
            return usage(of: system)
        }

        // Closed on exec from here on: no holder inherits it.
        if let ready {
            DescriptorFlags.setCloseOnExec(ready)
        }

        let order = system.order(agent, log)

        guard let program = system.program() else {
            log.error("The daemon does not know where its program is, and cannot start sessions")

            return EX_SOFTWARE
        }

        guard let path = socket else {
            return await system.ownDaemon?(program, order, ready, log) ?? EX_SOFTWARE
        }

        return await SessionDaemon.run(
            socket: path,
            program: program,
            executable: system.executable,
            build: system.build(),
            catalog: catalog.map { CatalogPlace(folder: $0) },
            order: order,
            kinship: system.kinship,
            tools: system.tools(),
            holderShell: holderShell,
            sending: system.sending(),
            log: log
        )
    }
}
