//
//  DaemonCatalog.swift
//  Hangar Agent
//

import HangarRelay

/// The catalog as a daemon serves it: the lock it holds (`CatalogLock`), the keeper
/// (`CatalogKeeper`), and the agent's socket (`AgentSocket`), on which every
/// connection is served in a task of its own (`CatalogConnection`). The listener
/// takes connections of this user's processes alone.
///
/// A daemon that finds the lock held leaves the catalog to the agent that holds it.
/// One that cannot read the catalog, or listen on the socket, serves its per-build
/// socket without it.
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

    /// How long a connection has to say `hello`.
    nonisolated static let usualHelloTime = Duration.seconds(5)

    let listener: SessionListener
    let keeper: CatalogKeeper

    private let lock: CatalogLock
    private let hello: CatalogReply
    private let helloTime: Duration
    private let log: SessionLog

    /// The connections being served, by themselves.
    private var connections: [ObjectIdentifier: CatalogConnection] = [:]

    private init(listener: SessionListener, keeper: CatalogKeeper, lock: CatalogLock, hello: CatalogReply, helloTime: Duration, log: SessionLog) {
        self.listener = listener
        self.keeper = keeper
        self.lock = lock
        self.hello = hello
        self.helloTime = helloTime
        self.log = log
    }

    /// Takes the catalog's lock, reads the catalog and listens on the agent's socket.
    ///
    /// - Parameters:
    ///   - socket: The agent's socket.
    ///   - replayLength: How many of the last events are kept for a subscriber that
    ///     comes back.
    ///   - hello: What `hello` is answered with, for the catalog's id.
    static func open(
        _ place: CatalogPlace,
        socket: String,
        helloTime: Duration = usualHelloTime,
        replayLength: Int = CatalogKeeper.usualReplayLength,
        log: SessionLog,
        hello: (String) -> CatalogReply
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
            keeper = try CatalogKeeper(file: CatalogFile(place: place), socketFolder: folder(of: socket), replayLength: replayLength, log: log)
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

        let catalog = DaemonCatalog(listener: listener, keeper: keeper, lock: lock, hello: hello(keeper.catalog.id), helloTime: helloTime, log: log)

        log.notice("The catalog \(keeper.catalog.id) at revision \(keeper.catalog.revision) is served on \(socket)")

        return .served(catalog)
    }

    /// The folder a path is in, without its last slash.
    private static func folder(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else {
            return "."
        }

        return String(path[..<slash])
    }

    /// Serves every connection that waits, each in a task of its own.
    func acceptWaiting() {
        for descriptor in listener.acceptWaiting() {
            guard let connection = CatalogConnection(descriptor, keeper: keeper, hello: hello, log: log) else {
                continue
            }

            let key = ObjectIdentifier(connection)

            connections[key] = connection

            Task {
                await connection.serve(helloTime: helloTime)

                self.connections[key] = nil
            }
        }
    }

    /// Makes the socket again when its file was deleted.
    func restoreIfLost() {
        listener.restoreIfLost()
    }

    /// Stops listening, ends every connection and lets the lock go.
    func close() {
        listener.close()

        for connection in connections.values {
            connection.close()
        }

        lock.release()
    }
}
