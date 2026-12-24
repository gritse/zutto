//
//  ServedCatalog.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A daemon that serves the catalog inside the test's process, as the agent's does:
/// its per-build socket, `d`, and the agent's, `a`, in a folder of the test's, with
/// the catalog in `c` beside them. Its `start` is refused, as the agent's is. A second one on the same folder is the daemon after a restart. Its holders
/// start nothing either (`FakeHolding`), unless a test hands it real ones, which
/// need a folder with a short path (`TemporaryFolder.short()`).
@MainActor
final class ServedCatalog {
    let folder: TemporaryFolder
    let daemonSocket: String
    let agentSocket: String
    let place: CatalogPlace
    let catalog: DaemonCatalog
    let holding: any SessionHolding

    private let signals: AsyncStream<Int32>.Continuation
    private var exit: Task<Int32, Never>?

    /// What `hello` on the agent's socket says, but the catalog's id.
    static func hello(catalog: String) -> CatalogReply {
        CatalogReply.hello(build: nil, pid: 77, executable: "/t/Zutto Agent", order: AgentOrder(number: 7, installed: 1000), catalog: catalog)
    }

    /// Limits no busy test run reaches: a test about one makes it small.
    nonisolated static let patient = CatalogServingLimits(helloTime: .seconds(60))

    /// - Parameters:
    ///   - folder: The folder of a daemon that served before, or `nil` for a new one.
    ///   - holders: The agent's holders, made for the sessions' folder, with the
    ///     reconciler, or `nil` for holders that start nothing.
    ///   - scan: What lists the holders for the reconciler, or `nil` for the
    ///     system's.
    ///   - copyDaemonIsGone: Whether another copy's daemon is gone now, for the
    ///     reconciler, or `nil` for one that never is.
    ///   - copyGoneAfter: How long it has to be found gone, by two looks.
    ///   - log: Where the catalog's keeper logs, for a test that reads it.
    init(
        in folder: TemporaryFolder? = nil,
        limits: CatalogServingLimits = patient,
        holders: (@MainActor (String) -> Holders)? = nil,
        scan: (@MainActor (String) -> [HolderProcess]?)? = nil,
        copyDaemonIsGone: (@MainActor (HolderProcess, String) -> Bool)? = nil,
        copyGoneAfter: Duration = CatalogReconciler.usualCopyGoneAfter,
        log: SessionLog = .none
    ) throws {
        let folder = try folder ?? TemporaryFolder()
        let (signals, signalled) = AsyncStream.makeStream(of: Int32.self)

        self.folder = folder
        self.signals = signalled
        daemonSocket = folder.url.path + "/d"
        agentSocket = folder.url.path + "/a"
        place = CatalogPlace(folder: folder.url.path + "/c")

        let real = holders?(folder.url.path)
        let holding: any SessionHolding = real ?? FakeHolding()

        self.holding = holding

        let listener = try SessionListener(path: daemonSocket)
        let opening = DaemonCatalog.open(place, socket: agentSocket, hello: Self.hello(catalog: ""), holding: holding, limits: limits, log: log)

        guard case .served(let catalog) = opening else {
            listener.close()
            throw CatalogNotServed()
        }

        self.catalog = catalog

        if let real {
            catalog.reconcile(with: real, scan: scan, copyDaemonIsGone: copyDaemonIsGone, copyGoneAfter: copyGoneAfter)
        }

        exit = Task {
            await SessionDaemon.serve(
                listener: listener,
                signals: signals,
                hello: DaemonReply.hello(build: nil, pid: 77, executable: "/t/Zutto Agent"),
                log: .none,
                work: DaemonWork(start: SessionDaemon.refusedStart, sessions: { 0 }),
                catalog: catalog
            )
        }
    }

    /// The catalog as the daemon keeps it.
    var kept: Catalog {
        catalog.keeper.catalog
    }

    /// The agent's holders, when it has them.
    var holders: Holders? {
        holding as? Holders
    }

    /// The holders that start nothing, when it has them.
    var fakeHolding: FakeHolding? {
        holding as? FakeHolding
    }

    /// Asks the daemon's per-build socket, as the app does.
    var connection: SessionDaemonConnection {
        SessionDaemonConnection(path: daemonSocket, limits: .patient)
    }

    /// A Zutto on the agent's socket that said `hello` and was answered.
    func peer() async throws -> CatalogPeer {
        let peer = try CatalogPeer(socket: agentSocket)

        #expect(await peer.hello()?.catalogID == kept.id)

        return peer
    }

    /// Waits for the daemon to end by itself, as after a hand-over, and says
    /// what it ended with.
    func exitStatus() async -> Int32? {
        await exit?.value
    }

    /// Stops the daemon, as the system does.
    func end() async {
        signals.yield(SIGTERM)

        _ = await exit?.value
    }

    struct CatalogNotServed: Error {}
}
