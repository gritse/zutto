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
}
