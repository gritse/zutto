//
//  Holders+Watching.swift
//  Zutto Agent
//

import ZuttoRelay

// Each holder that runs is watched (`HolderStatusWatch`) from the moment it listens or
// is adopted until it ends, when it takes watchers: one this agent started always,
// one a daemon before it started when its command line says so. A watch that is lost
// while its holder runs is dialled again at the next look (`watchAgain`). What the
// current watch of a holder hears goes to `whenHeard`; an older watch's is dropped.
//
// A shell that ended by itself, with an exit status, is kept for the look that finds
// its holder gone (`CatalogReconciler`): one that ran long enough closes its session,
// one that ended too soon after it started leaves it ended, so that why can be seen,
// as the app's early exit does. The look waits for the end of an ended holder's watch,
// which has heard everything then, or for a while at most (`hearsTheLastWord`).
//
// Each watch tells its holder the colors of the Zutto on this Mac, when it starts and
// whenever they change (`restyle`), so that a session no window shows answers with
// the colors in effect; the holder takes them only while no window is there.

extension Holders {
    /// How long a shell has to run for its own end to close its session: the app's
    /// early exit, under which a tab stays to say why.
    nonisolated static let earlyExit = Duration.seconds(1)

    func holder(at socket: String) -> HolderProcess? {
        guard case .running(let holder) = known(at: socket) else {
            return nil
        }

        return holder
    }

    func shellEndedByItself(at socket: String) -> Bool {
        shellsEndedByThemselves.contains { $0.socket == socket }
    }

    func shellEndedEarly(at socket: String) -> Bool {
        shellsEndedEarly.contains { $0.socket == socket }
    }

    /// Whether the watch of a holder that ended has still to say all it heard.
    func isStillHeard(at socket: String) -> Bool {
        statusWatches[socket] != nil && holder(at: socket) == nil
    }

    func forgetShellsEnded(at socket: String) {
        shellsEndedByThemselves = shellsEndedByThemselves.filter { $0.socket != socket }
        shellsEndedEarly = shellsEndedEarly.filter { $0.socket != socket }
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

        let watch = HolderStatusWatch(holder: holder, log: log) { [weak self] heard in
            self?.heard(heard, from: holder)
        }

        statusWatches[holder.socket] = watch

        if let watch {
            awaitingFirstReport.insert(holder.socket)

            if let colors {
                watch.restyle(with: colors)
            }
        }
    }

    /// Has every watched holder told these colors, and every holder watched later.
    func restyle(with colors: WindowColors) {
        self.colors = colors

        for watch in statusWatches.values {
            watch.restyle(with: colors)
        }
    }

    /// Dials again every holder that runs, takes watchers and is not watched: one
    /// whose watch was lost.
    func watchAgain() {
        for record in records.values {
            if case .running(let watch) = record.phase, statusWatches[watch.holder.socket] == nil {
                watchStatus(of: watch.holder)
            }
        }
    }

    /// Waits until every watch said what its program reports, a while at most: the
    /// statuses a subscriber is answered with are then those of now.
    func firstReports(within limit: Duration) async {
        let deadline = ContinuousClock.now + limit

        while !awaitingFirstReport.isEmpty, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    /// Has the look about a holder that ended wait for its watch's end, when it is
    /// watched; the watch is let go after a while.
    func hearsTheLastWord(of holder: HolderProcess) -> Bool {
        guard let watch = statusWatches[holder.socket], watch.holder == holder else {
            return false
        }

        Task { [weak self, lastWordTime] in
            try? await Task.sleep(for: lastWordTime)
            self?.statusWatches[holder.socket].flatMap { $0.holder == holder ? $0 : nil }?.cancel()
        }

        return true
    }

    func heard(_ heard: HolderStatusWatch.Heard, from holder: HolderProcess) {
        guard statusWatches[holder.socket]?.holder == holder else {
            return
        }

        switch heard {
        case .shellEnded(normally: true):
            let ranLongEnough = holder.age(at: HolderProcess.now()) >= Self.earlyExit

            if ranLongEnough {
                shellsEndedByThemselves.insert(holder)
            } else {
                shellsEndedEarly.insert(holder)
            }

        case .status:
            awaitingFirstReport.remove(holder.socket)

        case .over:
            statusWatches[holder.socket] = nil
            awaitingFirstReport.remove(holder.socket)

        case .title, .window, .shellEnded:
            break
        }

        whenHeard?(holder.socket, heard)

        // Everything the ended holder's watch heard is in: the look decides now.
        if heard == .over, self.holder(at: holder.socket) == nil {
            whenChanged?()
        }
    }
}
