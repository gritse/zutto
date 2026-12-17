//
//  DaemonCatalog.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// The catalog as a daemon serves it: the lock it holds (`CatalogLock`), the keeper
/// (`CatalogKeeper`), and the agent's socket (`AgentSocket`), on which every
/// connection is served in a task of its own (`CatalogConnection`). The listener
/// takes connections of this user's processes alone, and no more than a few at a
/// time.
///
/// A daemon that finds the lock held leaves the catalog to the agent that holds it,
/// or has a newer agent take it over (`DaemonCatalog+Retiring.swift`,
/// `CatalogHandover`). One that cannot read the catalog, or listen on the socket,
/// lets the lock go, and on a Mac serves its per-build socket without it; the agent
/// of a Linux machine ends, saying why to the `connect` that started it.
@MainActor
final class DaemonCatalog {
    /// What came of opening the catalog.
    enum Opening {
        case served(DaemonCatalog)

        /// Another agent holds the lock, as new as this one or newer.
        case held

        /// Another agent holds the lock, and did not hand the catalog over to this
        /// newer one, or could not be asked.
        case notTakenOver

        /// The catalog cannot be served, for this reason, which names the path, and
        /// the system's error or the file's format.
        case unavailable(String)
    }

    let listener: SessionListener
    let keeper: CatalogKeeper
    let limits: CatalogServingLimits

    let lock: CatalogLock
    let hello: CatalogReply
    let log: SessionLog

    /// What puts the sessions and their holders in step, when the daemon keeps
    /// holders of its own.
    var reconciler: CatalogReconciler?

    /// Whether it was taken over from an agent that kept it: its lost sessions are
    /// then not started again, as they were lost under an agent that ran.
    var wasTakenOver = false

    /// What says whether the agent's sessions end at logout, in the answer to each
    /// `hello`, or `nil` where nothing does: the agent of a Linux machine's alone.
    var logout: LogoutLook?

    /// The connections being served, by themselves.
    var connections: [ObjectIdentifier: CatalogConnection] = [:]

    /// The connections that were open when the catalog was handed over, whose
    /// last words are waited for before the daemon ends.
    var leaving: [CatalogConnection] = []

    /// Yields once the catalog was handed over to a newer agent (`retire`): the
    /// daemon then ends, with 0.
    let handedOver: AsyncStream<Void>
    let handOver: AsyncStream<Void>.Continuation

    init(listener: SessionListener, keeper: CatalogKeeper, lock: CatalogLock, hello: CatalogReply, limits: CatalogServingLimits, log: SessionLog) {
        self.listener = listener
        self.keeper = keeper
        self.lock = lock
        self.hello = hello
        self.limits = limits
        self.log = log
        (handedOver, handOver) = AsyncStream.makeStream(of: Void.self)
    }

    /// Has the sessions and the agent's holders kept in step (`CatalogReconciler`):
    /// at each `look`, and whenever the holders say that one ended or did not start.
    ///
    /// - Parameters:
    ///   - scan: What lists the holders, or `nil` for the system's.
    ///   - copyDaemonIsGone: Whether another copy's daemon is gone now, by a holder
    ///     of its and its build, or `nil` for one that never is (`CatalogReconciler`).
    ///   - copyGoneAfter: How long it has to be found gone, by two looks.
    func reconcile(
        with holders: Holders,
        scan: (@MainActor (String) -> [HolderProcess]?)? = nil,
        copyDaemonIsGone: (@MainActor (HolderProcess, String) -> Bool)? = nil,
        copyGoneAfter: Duration = CatalogReconciler.usualCopyGoneAfter
    ) {
        let reconciler = CatalogReconciler(keeper: keeper, holders: holders, log: log, scan: scan, copyDaemonIsGone: copyDaemonIsGone, copyGoneAfter: copyGoneAfter)

        reconciler.restartsLost = !wasTakenOver

        holders.whenChanged = { [weak reconciler] in
            reconciler?.run()
        }

        self.reconciler = reconciler
    }

    /// Makes the socket again when its file was deleted, and looks whether the
    /// sessions and their holders agree: holders that run are adopted, and what
    /// differs is put right; a holder whose watch was lost is watched again.
    func look() {
        listener.restoreIfLost()
        reconciler?.run()
        reconciler?.holders.watchAgain()
    }

    /// Stops listening, ends every connection and lets the lock go, after the
    /// socket's file is gone.
    func close() {
        keeper.close()
        listener.close()

        for connection in connections.values {
            connection.close()
        }

        lock.release()
    }
}
