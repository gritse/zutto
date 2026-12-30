//
//  ToolAgent.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// `zutto-session` as the agent of a Linux machine: `daemon` and `connect` alone, in
/// the agent's own places (`LinuxAgentPlaces`), of the kind the environment says
/// (`AgentKind`). Nothing starts the daemon but `connect` (`AgentStart`): no
/// service of the system, no job at login, no link and no copy. After an update the
/// program on the `PATH` is the newer one, and the next `connect` has its daemon take
/// the catalog over from the one that runs. Its holders are
/// started from the file it runs, and every `zutto-session` that serves a socket in
/// its folder is its own (`OneProgramKinship`). A daemon that cannot serve the
/// catalog ends at once, saying why, as nothing else would end it.
///
/// The daemon's socket is named by its build, `<number>-<installed>`: Zutto Agent's
/// build number compiled in, and when the program's file was last changed, as read
/// at its start. Its `hello` says when its sessions end at logout (`LogoutFate`).
@MainActor
enum ToolAgent {
    /// The daemon in the agent's places, which says on `ready` whether it serves the
    /// catalog, for the `connect` that started it.
    static func daemon(
        program: SessionProgram,
        order: AgentOrder?,
        ready: Int32?,
        kinship: @escaping @Sendable (String) -> any HolderKinship,
        sending: any PushSending,
        log: SessionLog
    ) async -> Int32 {
        guard let kind = AgentKind(environment: ProcessInfo.processInfo.environment) else {
            SessionProcess.say("\(DaemonProgram.linkName): \(AgentKind.refusal)\n")
            ready.map(AgentReadiness.failed(AgentKind.refusal).say(on:))

            return EX_USAGE
        }

        let places = LinuxAgentPlaces.ofThisMachine(kind: kind)

        if let refusal = places.prepareSocketFolder() {
            log.error("The agent's folder cannot be used: \(refusal)")
            ready.map(AgentReadiness.failed("its folder cannot be used: \(refusal)").say(on:))

            return SessionDaemon.Status.cannotListen
        }

        // The cleaner of temporary files leaves the folder alone for as long as the
        // agent runs: the descriptor is never closed.
        places.holdAgainstCleaners()

        let build = ProgramBuild(text: "\(order?.number ?? 0)-\(order?.installed ?? 0)")
        let old = OldSessions(places: places, log: log)

        return await SessionDaemon.run(
            socket: places.daemonSocket(of: build),
            program: program,
            executable: Platform.thisProgram,
            build: build,
            catalog: places.catalog,
            order: order,
            kinship: kinship,
            ready: ready,
            endsWithoutCatalog: true,
            whenServing: {
                _ = await old.endOnce()
            },
            logout: SystemLogoutFacts(),
            sending: sending,
            log: log
        )
    }

    /// Reaches the agent's socket in its places, its daemon started first when nobody
    /// keeps the catalog, or when the agent that keeps it comes before this program,
    /// which is the newer one the person installed: its daemon has the catalog handed
    /// over (`AgentStart`).
    static func connect() async -> Int32 {
        guard let kind = AgentKind(environment: ProcessInfo.processInfo.environment) else {
            SessionProcess.say("\(DaemonProgram.linkName): \(AgentKind.refusal)\n")

            return EX_USAGE
        }

        guard let program = Platform.programToStart else {
            SessionProcess.say("\(DaemonProgram.linkName): the program does not know where its file is, and cannot start its agent\n")

            return SessionExitStatus.systemFailure
        }

        let log = SessionLog.ofTheSession

        return await AgentStart.connect(
            .ofThisMachine(kind: kind),
            startingFrom: program,
            calledAs: Platform.thisProgram ?? DaemonProgram.linkName,
            name: DaemonProgram.linkName,
            order: AgentSystem.tool.order(nil, log),
            log: log
        )
    }
}
