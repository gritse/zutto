//
//  CatalogReconciler.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

/// Puts the catalog's sessions and the holders that run in step (#100): when the
/// daemon starts serving, after any holder ends or does not start, and at the
/// daemon's look every minute. The daemon owns it (`DaemonCatalog`).
///
/// It goes by the socket, which a session has in the catalog and a holder on its
/// command line, never by a process id, which the catalog does not keep. It looks at
/// this user's processes that serve a socket in the sessions' folder, and at the
/// files there, and nowhere else; only a holder of this agent's own program, or of
/// another copy's for a session the catalog has (one the daemon before a hand-over
/// started), is its to adopt or end, never one of the agent inside an app. What it decides for each socket is in a table
/// (`CatalogReconciler+Verdict.swift`) from facts it reads first
/// (`CatalogReconciler+Facts.swift`); what it changes in the catalog goes through
/// the keeper's `commit`, all of one look in one write, and one the file did not
/// take is decided again at the next look.
///
/// Guards against ending what is live: the catalog has a session before its holder
/// is started; a holder being started or ended, or younger than the grace, is left
/// alone, and so is a socket another program serves; a holder that no session has
/// is left alone too when the catalog started without a file, as it may be a
/// session of a catalog that was lost; and a look that cannot tell what runs
/// decides nothing. A catalog that cannot be read is not served, and nothing
/// reconciles it; one that was closed is not changed any more.
@MainActor
final class CatalogReconciler {
    unowned let keeper: CatalogKeeper
    unowned let holders: Holders
    let log: SessionLog

    /// The holders this agent may not end, which a look said in the log: each is
    /// said once, while it runs.
    private var spared: Set<HolderProcess> = []

    /// What lists the holders in a folder: the system's, or a test's.
    let scan: @MainActor (String) -> [HolderProcess]?

    /// Whether a daemon answers on the per-build socket of the copy of this build,
    /// whose holders are its own while it does.
    let copyDaemonAnswers: @MainActor (String) -> Bool

    /// - Parameters:
    ///   - scan: What lists the holders, or `nil` for the system's.
    ///   - copyDaemonAnswers: Whether another copy's daemon answers, by the build
    ///     of the copy; `nil` for one that always does, so that no other copy's
    ///     holder that the catalog does not have is ever ended.
    init(
        keeper: CatalogKeeper,
        holders: Holders,
        log: SessionLog,
        scan: (@MainActor (String) -> [HolderProcess]?)? = nil,
        copyDaemonAnswers: (@MainActor (String) -> Bool)? = nil
    ) {
        self.keeper = keeper
        self.holders = holders
        self.log = log
        self.scan = scan ?? { folder in
            ProgramProcesses.holders(inside: folder)
        }
        self.copyDaemonAnswers = copyDaemonAnswers ?? { _ in true }
    }

    /// Whether a daemon listens on a copy's per-build socket beside this daemon's:
    /// connecting to it is enough, and takes no time on this Mac.
    static func daemonAnswers(ofCopy build: String, besideDaemon daemon: String) -> Bool {
        guard let descriptor = try? SessionSocket.connect(to: DaemonSocket.path(ofCopy: build, besideDaemon: daemon)) else {
            return false
        }

        close(descriptor)

        return true
    }

    /// Looks once, and puts right what differs.
    func run() {
        guard !keeper.isClosed else {
            return
        }

        guard let places = places() else {
            log.notice("The holders cannot be told apart now: the sessions are looked at again later")

            return
        }

        var changed = keeper.catalog
        var events: [CatalogEvent] = []
        var adopted: [HolderProcess] = []
        var ended: [HolderProcess] = []
        var spareNow: Set<HolderProcess> = []

        for place in places {
            let verdict = Self.verdict(place.entry, place.holder, file: place.file, startedWithoutFile: keeper.startedWithoutFile)
            let event: CatalogEvent?

            switch verdict {
            case .endSession:
                event = place.session.flatMap { changed.end(session: $0.id) }

            case .restartSession:
                event = place.session.flatMap { changed.restart(session: $0.id) }

            case .leave, .adopt, .endHolder, .spareHolder:
                event = nil
            }

            if let event {
                events.append(event)
            }

            if let process = place.process {
                switch verdict {
                case .adopt, .restartSession:
                    adopted.append(process)

                case .endHolder:
                    ended.append(process)

                case .spareHolder:
                    spareNow.insert(process)

                case .leave, .endSession:
                    break
                }
            }

            if Self.removesSocket(place.holder, file: place.file) {
                log.notice("The socket \(place.socket) was left by a session that is gone, and is removed")
                unlink(place.socket)
            }
        }

        if !events.isEmpty, !keeper.commit(changed, events: events) {
            log.error("What the reconciler found was not written: it is looked at again later")
        }

        for process in adopted {
            holders.adopt(process)
        }

        for process in ended {
            log.notice("A holder that the catalog does not have is ended: process \(process.pid) on \(process.socket)")
            holders.terminate(process)
        }

        for process in spareNow.subtracting(spared) {
            log.error("A holder that the catalog does not have runs, process \(process.pid) on \(process.socket): it is left running, because the catalog started without a file")
        }

        spared = spareNow
    }
}
