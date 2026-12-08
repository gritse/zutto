//
//  CatalogKeeper+Ending.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

// What the keeper does when it is asked to `end` every session ("End All Sessions and
// Quit", decision 11): every workspace of the catalog is closed with its sessions, so
// that nothing is kept and nothing starts again at any start; the sessions waiting to
// be started again at the agent's start are not started any more, and no session is
// made or started again until the answer; every holder is ended, one being started
// once it listens, and the answer waits until none is left, a while at most, after
// which those left are killed. The login job goes before the answer, as the agent is
// the one that writes it. An `end` of one session is refused: nothing asks it.

extension CatalogKeeper {
    /// How long the holders that `end` ends have before the answer, more than the
    /// end time a holder has before it is killed.
    nonisolated static let endLimit = HolderProcess.endTime + .seconds(5)

    /// How many times the catalog is looked at again after its holders were ended,
    /// should something be in it still.
    nonisolated static let endRounds = 3

    /// Closes every workspace and session, and answers once their holders are gone.
    func end(_ request: CatalogRequest) async -> CatalogReply {
        guard request.all == true else {
            return .refused(id: request.id, "end is asked of every session, with all")
        }

        isEndingAll = true
        lostRestarts.cancel()

        defer {
            isEndingAll = false
        }

        for _ in 0..<Self.endRounds {
            let sockets = catalog.sessions.map(\.socket)

            guard closeEverything() else {
                return .cannotWrite(id: request.id)
            }

            guard await holding.endAll(sockets, within: Self.endLimit) else {
                return CatalogReply(id: request.id, status: SessionExitStatus.noAnswer, message: "what runs on this Mac cannot be told: holders may still run")
            }

            if catalog.workspaces.isEmpty, catalog.sessions.isEmpty {
                removeLoginJobs()

                return .done(id: request.id, revision: catalog.revision)
            }
        }

        return CatalogReply(id: request.id, status: SessionExitStatus.noAnswer, message: "the catalog still had workspaces after every one was closed")
    }

    /// Closes every workspace with its sessions, and every session no workspace
    /// has, in one commit, which ends their holders.
    ///
    /// - Returns: Whether it was written, or there was nothing to close.
    private func closeEverything() -> Bool {
        var changed = catalog
        var events: [CatalogEvent] = []

        for workspace in catalog.workspaces {
            events += changed.apply(.close(id: 0, workspace: workspace.id), socketFolder: socketFolder).events
        }

        for session in changed.sessions {
            events += changed.apply(.close(id: 0, workspace: session.workspace, session: session.id), socketFolder: socketFolder).events
        }

        guard !events.isEmpty else {
            return true
        }

        log.notice("Every workspace and session is closed, as asked: \(events.count) changes")

        return commit(changed, events: events)
    }

    /// Takes the login job away, so that nothing starts at the next login.
    private func removeLoginJobs() {
        for file in loginJob?.files ?? [] {
            try? FileManager.default.removeItem(atPath: file)
            log.notice("Hangar Agent no longer starts at login: \(file)")
        }
    }
}
