//
//  SessionDaemon+Catalog.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// Starting to keep the catalog: opened, or taken over from an older agent, its holders
// reconciled, and what the keeper points at itself pointed at this daemon's program
// (`KeeperLinks`): on a Mac the stable link, through which Zutto on another Mac
// reaches whoever keeps the catalog, and the launch agent that starts at login at
// this daemon's copy.

extension SessionDaemon {
    /// What the per-build socket's `start` comes to, always, also while the catalog
    /// is handed over: a refusal (`DaemonReply.startRefusedStatus`).
    nonisolated static let refusedStart: @Sendable (String) async -> SessionStarter.Outcome = { _ in
        .failed(DaemonReply.startRefusedStatus, DaemonReply.startRefusedMessage)
    }

    /// What came of starting to keep the catalog.
    enum CatalogStart {
        /// It is served.
        case served(DaemonCatalog)

        /// It cannot be served, for this reason: on a Mac the per-build socket is
        /// served alone; the agent of a Linux machine ends.
        case unserved(String)

        /// The daemon ends with this status.
        case exits(Int32)
    }

    /// Opens the catalog in a place, served beside the daemon's socket, or takes it
    /// over; once it is served, points the links at the program.
    ///
    /// - Parameters:
    ///   - kinship: Which of the holders listed are this agent's
    ///     (`AgentSystem.kinship`).
    ///   - tools: The folder of the link to `zutto`, the app's tool, which the
    ///     holders' shells are told, or `nil`.
    static func startCatalog(
        _ place: CatalogPlace,
        besideDaemon path: String,
        program: SessionProgram,
        executable: String? = nil,
        build: ProgramBuild?,
        order: AgentOrder?,
        links: any KeeperLinks = NoKeeperLinks(),
        kinship: @escaping @Sendable (String) -> any HolderKinship,
        tools: String? = nil,
        holderShell: String?,
        log: SessionLog
    ) async -> CatalogStart {
        // `open` names the catalog in it.
        let hello = CatalogReply.hello(
            build: build,
            pid: getpid(),
            executable: executable ?? program.executable,
            order: order,
            catalog: "",
            version: AgentProgram.version
        )

        let socket = AgentSocket.path(besideDaemon: path)
        // The shells are told the folder of `zutto`, the app's tool, when it is there.
        let holders = Holders(program: program, kinship: kinship, folder: SessionSocket.folder(of: socket), shellProgram: holderShell, tools: tools, log: log)

        switch await openTakingOver(place, socket: socket, hello: hello, holding: holders, order: order, log: log) {
        case .served(let served):
            // Another copy's holder that the catalog does not have is an orphan
            // once that copy's daemon is gone: nothing on its socket beside this
            // one's, and no process of its program as a daemon.
            served.reconcile(with: holders, copyDaemonIsGone: { holder, build in
                CatalogReconciler.daemonIsGone(ofCopy: build, besideDaemon: path, program: holder.executable)
            })

            links.point(at: program.executable, log: log)
            served.keeper.links = links

            return .served(served)

        case .held:
            return .exits(Status.catalogKept)

        case .notTakenOver:
            // Not 0: on a Mac the system starts it again a little later, to try
            // again; on Linux the next `connect` does.
            return .exits(Status.notTakenOver)

        case .unavailable(let reason):
            return .unserved(reason)
        }
    }
}
