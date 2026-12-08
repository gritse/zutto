//
//  Holders+Watching.swift
//  Hangar Agent
//

import HangarRelay

// Each holder that runs is watched (`HolderStatusWatch`) from the moment it listens or
// is adopted until it ends, when it takes watchers: one this agent started always,
// one a daemon before it started when its command line says so. What a watcher
// hears goes to `whenHeard`; that a shell ended by itself is kept here, for the
// look that finds its holder gone (`CatalogReconciler`).

extension Holders {
    func holder(at socket: String) -> HolderProcess? {
        guard case .running(let holder) = known(at: socket) else {
            return nil
        }

        return holder
    }

    func shellEndedByItself(at socket: String) -> Bool {
        shellsEndedByThemselves.contains(socket)
    }

    /// Watches a holder that runs, if it takes watchers and is not watched yet.
    func watchStatus(of holder: HolderProcess) {
        guard holder.isWatchable else {
            log.notice("The holder of \(holder.socket), process \(holder.pid), takes no watcher: what runs in it is not known")

            return
        }

        guard statusWatches[holder.socket]?.holder != holder else {
            return
        }

        statusWatches[holder.socket]?.cancel()
        statusWatches[holder.socket] = HolderStatusWatch(holder: holder, log: log) { [weak self] heard in
            self?.heard(heard, from: holder)
        }
    }

    private func heard(_ heard: HolderStatusWatch.Heard, from holder: HolderProcess) {
        switch heard {
        case .shellEnded(normally: true):
            shellsEndedByThemselves.insert(holder.socket)

        case .over:
            if statusWatches[holder.socket]?.holder == holder {
                statusWatches[holder.socket] = nil
            }

        case .status, .title, .shellEnded:
            break
        }

        whenHeard?(holder.socket, heard)
    }
}
