//
//  DaemonCatalog.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

/// The catalog as a daemon serves it: the lock it holds (`CatalogLock`), the keeper
/// (`CatalogKeeper`), and the agent's socket (`AgentSocket`), on which every
/// connection is served in a task of its own (`CatalogConnection`). The listener
/// takes connections of this user's processes alone, and no more than a few at a
/// time.
///
/// A daemon that finds the lock held leaves the catalog to the agent that holds it,
/// or has a newer agent take it over (`DaemonCatalog+Retiring.swift`,
/// `CatalogHandover`). One that cannot read the catalog, or listen on the socket,
/// serves its per-build socket without it, and lets the lock go.
@MainActor
final class DaemonCatalog {
    /// What came of opening the catalog.
    enum Opening {
        case served(DaemonCatalog)

        /// Another agent holds the lock.
        case held

        /// The catalog cannot be served, for the reason in the log.
        case unavailable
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

    /// The connections being served, by themselves.
    var connections: [ObjectIdentifier: CatalogConnection] = [:]

    /// Yields once the catalog was handed over to a newer agent (`retire`): the
    /// daemon then ends, with 0.
    let handedOver: AsyncStream<Void>
    let handOver: AsyncStream<Void>.Continuation

    private init(listener: SessionListener, keeper: CatalogKeeper, lock: CatalogLock, hello: CatalogReply, limits: CatalogServingLimits, log: SessionLog) {
        self.listener = listener
        self.keeper = keeper
        self.lock = lock
        self.hello = hello
        self.limits = limits
        self.log = log
        (handedOver, handOver) = AsyncStream.makeStream(of: Void.self)
    }

    /// Takes the catalog's lock, reads the catalog and listens on the agent's socket.
    ///
    /// - Parameters:
    ///   - socket: The agent's socket.
    ///   - hello: What `hello` is answered with: its `catalog_id` is set here.
    ///   - holding: What starts and ends the sessions' holders.
    static func open(
        _ place: CatalogPlace,
        socket: String,
        hello: CatalogReply,
        holding: any SessionHolding,
        limits: CatalogServingLimits = .usual,
        log: SessionLog
    ) -> Opening {
        let lock: CatalogLock
        let keeper: CatalogKeeper
        let listener: SessionListener

        do throws(CatalogLock.Failure) {
            lock = try CatalogLock.take(at: place.lock)
        } catch .held {
            log.notice("Another agent keeps the catalog in \(place.folder)")

            return .held
        } catch {
            log.error("The catalog's lock in \(place.folder) cannot be taken (\(error)), and the catalog is not served")

            return .unavailable
        }

        do throws(CatalogFile.Failure) {
            let folder = SessionSocket.folder(of: socket)

            keeper = try CatalogKeeper(
                file: CatalogFile(place: place),
                socketFolder: folder,
                holding: holding,
                replayLength: limits.replayLength,
                log: log
            )
        } catch {
            log.error("The catalog in \(place.folder) cannot be kept (\(error)), and is not served")

            return .unavailable
        }

        do throws(SessionSocketError) {
            listener = try SessionListener(path: socket, log: log)
        } catch {
            log.error("The catalog cannot be served on \(socket): \(error.message)")

            return .unavailable
        }

        var greeting = hello

        greeting.catalogID = keeper.catalog.id

        log.notice("The catalog \(keeper.catalog.id) at revision \(keeper.catalog.revision) is served on \(socket)\(keeper.startedWithoutFile ? ", new" : "")")

        return .served(DaemonCatalog(listener: listener, keeper: keeper, lock: lock, hello: greeting, limits: limits, log: log))
    }

    /// Serves every connection that waits, each in a task of its own, up to the
    /// most it serves at once: one more is closed at once.
    func acceptWaiting() {
        for descriptor in listener.acceptWaiting() {
            guard connections.count < limits.connections else {
                log.error("A connection to the catalog was refused: \(limits.connections) are served already")
                Darwin.close(descriptor)

                continue
            }

            guard let transport = DescriptorTransport(socket: descriptor, sendLimit: limits.sendLimit, log: log) else {
                continue
            }

            let connection = CatalogConnection(transport, keeper: keeper, hello: hello)
            let key = ObjectIdentifier(connection)

            connections[key] = connection

            connection.retire = { [weak self] request in
                await self?.retire(request, asker: key) ?? .handingOver(id: request.id)
            }

            connection.whenRetired = { [weak self] in
                self?.handOver.yield()
            }

            Task {
                await connection.serve(helloTime: limits.helloTime, backlog: limits.backlog)

                self.connections[key] = nil
            }
        }
    }

    /// Has the sessions and the agent's holders kept in step (`CatalogReconciler`):
    /// at each `look`, and whenever the holders say that one ended or did not start.
    ///
    /// - Parameter scan: What lists the holders, or `nil` for the system's.
    func reconcile(with holders: Holders, scan: (@MainActor (String) -> [HolderProcess]?)? = nil) {
        let reconciler = CatalogReconciler(keeper: keeper, holders: holders, log: log, scan: scan)

        holders.whenChanged = { [weak reconciler] in
            reconciler?.run()
        }

        self.reconciler = reconciler
    }

    /// Makes the socket again when its file was deleted, and looks whether the
    /// sessions and their holders agree: holders that run are adopted, and what
    /// differs is put right.
    func look() {
        listener.restoreIfLost()
        reconciler?.run()
    }

    /// Starts a session for the per-build socket's `start`, which the catalog has
    /// without a workspace.
    func startUnfiled(socket: String) async -> SessionStarter.Outcome {
        await keeper.startUnfiled(socket: socket)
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
