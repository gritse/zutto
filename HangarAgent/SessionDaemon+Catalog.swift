//
//  SessionDaemon+Catalog.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

// Starting to keep the catalog: opened, or taken over from an older agent, its holders
// reconciled, and the stable link pointed at this daemon's program, through which
// Hangar on another Mac reaches whoever keeps the catalog (`StableLink`).

extension SessionDaemon {
    /// The status the per-build socket's `start` is answered with: a session is
    /// started for the catalog only, asked on the agent's socket (`create`). The word
    /// keeps its meaning, a session that could not be started (`SessionExitStatus.noSession`),
    /// so that whoever asks it takes the answer as an older daemon's whose catalog
    /// could not be served.
    nonisolated static let startRefusedStatus = SessionExitStatus.noSession

    /// What the log of whoever asked `start` says.
    nonisolated static let startRefused = "this agent starts sessions for its catalog only: ask its socket"

    /// What came of starting to keep the catalog.
    enum CatalogStart {
        /// It is served.
        case served(DaemonCatalog)

        /// It cannot be served: the per-build socket is served alone.
        case unserved

        /// The daemon ends with this status.
        case exits(Int32)
    }

    /// Opens the catalog in a place, served beside the daemon's socket, or takes it
    /// over; once it is served, points the link, when there is one, at the program.
    static func startCatalog(
        _ place: CatalogPlace,
        besideDaemon path: String,
        program: SessionProgram,
        build: ProgramBuild?,
        order: AgentOrder?,
        link: String?,
        holderShell: String?,
        log: SessionLog
    ) async -> CatalogStart {
        // `open` names the catalog in it.
        let hello = CatalogReply.hello(build: build, pid: getpid(), executable: program.executable, order: order, catalog: "")

        let socket = AgentSocket.path(besideDaemon: path)
        let holders = Holders(program: program, folder: SessionSocket.folder(of: socket), shellProgram: holderShell, log: log)

        switch await openTakingOver(place, socket: socket, hello: hello, holding: holders, order: order, log: log) {
        case .served(let served):
            // Another copy's holder that the catalog does not have is an orphan
            // once no daemon answers on that copy's socket beside this one's.
            served.reconcile(with: holders, copyDaemonAnswers: { build in
                CatalogReconciler.daemonAnswers(ofCopy: build, besideDaemon: path)
            })

            if let link {
                point(link, at: program.executable, log: log)
            }

            return .served(served)

        case .held:
            return .exits(Status.catalogKept)

        case .notTakenOver:
            // Not 0: the system starts it again a little later, to try again.
            return .exits(Status.notTakenOver)

        case .unavailable:
            return .unserved
        }
    }

    /// Points the stable link at its program. One that cannot be pointed is said in
    /// the log, and the catalog is served all the same.
    private static func point(_ link: String, at program: String, log: SessionLog) {
        do throws(StableLink.Failure) {
            try StableLink.point(link, at: program)
        } catch {
            log.error("The link \(link) could not be pointed at \(program): \(error.message)")
        }
    }
}
