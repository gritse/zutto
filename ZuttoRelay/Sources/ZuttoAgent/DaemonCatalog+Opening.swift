//
//  DaemonCatalog+Opening.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// Opening the catalog: the lock first, then the file, then the agent's socket, so that
// only the agent that holds the lock ever listens there.

extension DaemonCatalog {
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
            let reason = error.reason(at: place.lock)

            log.error("The catalog is not served: \(reason)")

            return .unavailable(reason)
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
            let reason = error.reason(at: place)

            log.error("The catalog is not served: \(reason)")

            return .unavailable(reason)
        }

        do throws(SessionSocketError) {
            listener = try SessionListener(path: socket, log: log)
        } catch {
            let reason = "the catalog's socket \(socket) cannot be listened on: \(error.message)"

            log.error("The catalog is not served: \(reason)")

            return .unavailable(reason)
        }

        var greeting = hello

        greeting.catalogID = keeper.catalog.id

        log.notice("The catalog \(keeper.catalog.id) at revision \(keeper.catalog.revision) is served on \(socket)\(keeper.startedWithoutFile ? ", new" : "")")

        return .served(DaemonCatalog(listener: listener, keeper: keeper, lock: lock, hello: greeting, limits: limits, log: log))
    }
}
