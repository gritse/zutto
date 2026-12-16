//
//  SessionDaemon+Catalog.swift
//  Zutto Agent
//

import Darwin
import ZuttoRelay

// Starting to keep the catalog: opened, or taken over from an older agent, its holders
// reconciled, the stable link pointed at this daemon's program, through which
// Zutto on another Mac reaches whoever keeps the catalog (`StableLink`), and the
// launch agent that starts at login at this daemon's copy (`LoginJob`).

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
        loginJob: LoginJob? = nil,
        holderShell: String?,
        log: SessionLog
    ) async -> CatalogStart {
        // `open` names the catalog in it.
        let hello = CatalogReply.hello(build: build, pid: getpid(), executable: program.executable, order: order, catalog: "")

        let socket = AgentSocket.path(besideDaemon: path)
        // The shells are told the folder of `zutto`, the app's tool, when it is there.
        let holders = Holders(program: program, folder: SessionSocket.folder(of: socket), shellProgram: holderShell, tools: StableLink.folder(of: .ofThisApp), log: log)

        switch await openTakingOver(place, socket: socket, hello: hello, holding: holders, order: order, log: log) {
        case .served(let served):
            // Another copy's holder that the catalog does not have is an orphan
            // once that copy's daemon is gone: nothing on its socket beside this
            // one's, and no process of its program as a daemon.
            served.reconcile(with: holders, copyDaemonIsGone: { holder, build in
                CatalogReconciler.daemonIsGone(ofCopy: build, besideDaemon: path, program: holder.executable)
            })

            if let link {
                point(link, at: program.executable, log: log)
            }

            if let loginJob {
                point(loginJob, log: log)
                served.keeper.loginJob = loginJob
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

    /// Has this copy start at login, and no other. One that cannot be pointed is
    /// said in the log, and the catalog is served all the same.
    static func point(_ loginJob: LoginJob, log: SessionLog) {
        do throws(LoginJob.Failure) {
            try loginJob.point()
            log.notice("The copy starts at login: \(loginJob.file)")
        } catch {
            log.error("The copy cannot be made to start at login: \(error)")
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
