//
//  CatalogReconciler.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// Puts the catalog's sessions and the holders that run in step (#100): when the
/// daemon starts serving, after any holder ends or does not start, and at the
/// daemon's look every minute. The daemon owns it (`DaemonCatalog`). After its first
/// look that decides anything, the keeper starts again every session that is ended
/// as `lost` (`CatalogKeeper+Restarting.swift`): those it found running without a
/// holder, gone while no agent ran, and those lost before.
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

    /// Whether a look decided anything yet: after the first one that does, the
    /// keeper starts the lost sessions again (`CatalogKeeper+Restarting.swift`).
    private var hasLooked = false

    /// Whether the first look has the lost sessions started again: not in a
    /// catalog taken over from an agent that ran (`DaemonCatalog.wasTakenOver`).
    var restartsLost = true

    /// What lists the holders in a folder: the system's, or a test's.
    let scan: @MainActor (String) -> [HolderProcess]?

    /// Whether the daemon of another copy is gone now, by a holder of that copy's
    /// program and the copy's build: whose holders the catalog does not have are
    /// that daemon's while it is not.
    let copyDaemonIsGone: @MainActor (HolderProcess, String) -> Bool

    /// How long after a look first found another copy's daemon gone it counts as
    /// gone, when a look finds it so again: one look is never enough.
    let copyGoneAfter: Duration

    /// When a look first found each other copy's daemon gone, by build, in
    /// microseconds since 1970, until a look finds it there again.
    var copyGoneSince: [String: UInt64] = [:]

    /// The usual time for `copyGoneAfter`.
    nonisolated static let usualCopyGoneAfter = Duration.seconds(60)

    /// - Parameters:
    ///   - scan: What lists the holders, or `nil` for the system's.
    ///   - copyDaemonIsGone: Whether another copy's daemon is gone now; `nil` for
    ///     one that never is, so that no other copy's holder that the catalog does
    ///     not have is ever ended.
    ///   - copyGoneAfter: How long another copy's daemon has to be found gone, by
    ///     two looks, before its holders are the agent's to end.
    init(
        keeper: CatalogKeeper,
        holders: Holders,
        log: SessionLog,
        scan: (@MainActor (String) -> [HolderProcess]?)? = nil,
        copyDaemonIsGone: (@MainActor (HolderProcess, String) -> Bool)? = nil,
        copyGoneAfter: Duration = usualCopyGoneAfter
    ) {
        self.keeper = keeper
        self.holders = holders
        self.log = log
        self.scan = scan ?? { folder in
            ProgramProcesses.holders(inside: folder)
        }
        self.copyDaemonIsGone = copyDaemonIsGone ?? { _, _ in false }
        self.copyGoneAfter = copyGoneAfter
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
            // What the ended holder's watch still has to say decides: the look comes
            // again at its end.
            case .endSession where holders.isStillHeard(at: place.socket):
                event = nil

            // A shell that ended by itself, with no window to show it, closes its
            // session, as a window closes its tab, unless it ended too soon.
            case .endSession where holders.shellEndedByItself(at: place.socket):
                event = place.session.flatMap { changed.close(session: $0.id) }

            case .endSession:
                let reason: CatalogEndReason = holders.shellEndedEarly(at: place.socket) ? .exited : .lost

                event = place.session.flatMap { changed.end(session: $0.id, because: reason) }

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

        let isFirst = !hasLooked

        hasLooked = true

        if !events.isEmpty, !keeper.commit(changed, events: events) {
            log.error("What the reconciler found was not written: it is looked at again later")
        }

        // Lost while no agent ran, as when the Mac restarted, or before: started
        // again at a start, not at a hand-over.
        if isFirst, restartsLost {
            restartLost(besides: Set(places.filter { $0.holder != .none }.map(\.socket)))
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

    /// Has the keeper start again every session ended as `lost` whose socket no
    /// holder serves: a Mac that shuts down may end a holder before its agent, which
    /// then tells its session lost itself. One ended as `renewing` counts as lost: an
    /// agent that ended before it started it again leaves it so.
    private func restartLost(besides held: Set<String>) {
        let lost = keeper.catalog.sessions.filter { CatalogKeeper.isStartedAgainAtAStart($0) && !held.contains($0.socket) }

        keeper.restartLost(lost.map(\.id))
    }
}
