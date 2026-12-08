//
//  CatalogReconciler.swift
//  Hangar Agent
//

import Darwin
import Foundation
import HangarRelay

/// Puts the catalog's sessions and the holders that run in step (#100): at the
/// daemon's start, after any holder ends, and at the daemon's look every minute.
///
/// It goes by the socket, which a session has in the catalog and a holder on its
/// command line, never by a process id, which the catalog does not keep. It looks at
/// this user's processes that run this agent's own program as `session serve`, and
/// at the files in the sessions' folder, and nowhere else: a holder of another copy
/// of the agent is that copy's daemon's. What it decides for each socket is in a
/// table (`CatalogReconciler+Verdict.swift`); what it changes in the catalog goes
/// through the keeper's `commit`, all of one look in one write, and one the file did
/// not take is decided again at the next look.
///
/// Guards against ending what is live: the catalog has a session before its holder
/// is started, a holder being started or younger than the grace is left alone, and a
/// holder that no session has is left alone too when the catalog started without a
/// file, as it may be a session of a catalog that was lost. A catalog that cannot be
/// read is not served, and nothing reconciles it.
@MainActor
final class CatalogReconciler {
    private unowned let keeper: CatalogKeeper
    private unowned let holders: Holders
    private let log: SessionLog

    /// The holders left alone that were said in the log, so that each is said once.
    private var spared: Set<HolderProcess> = []

    init(keeper: CatalogKeeper, holders: Holders, log: SessionLog) {
        self.keeper = keeper
        self.holders = holders
        self.log = log
    }

    /// Looks once, and puts right what differs.
    func run() {
        let catalog = keeper.catalog
        let now = HolderProcess.now()
        let found = holders.found()
        let files = socketFiles(at: now)
        let sockets = Set(catalog.sessions.map(\.socket) + found.map(\.socket) + files.keys)
        var served: Set<String>?
        var changed = catalog
        var events: [CatalogEvent] = []
        var adopted: [HolderProcess] = []
        var ended: [HolderProcess] = []

        for socket in sockets.sorted() {
            let session = catalog.sessions.first { $0.socket == socket }
            let process = found.filter { $0.socket == socket }.min { $0.started < $1.started }
            let holder = holder(at: socket, process, now: now)
            var file = SocketFile.none

            if let young = files[socket] {
                if young {
                    file = .young
                } else if holder != .none {
                    file = .inUse
                } else {
                    served = served ?? ProgramProcesses.servedPaths(inside: holders.folder)
                    file = served?.contains(socket) == true ? .inUse : .stale
                }
            }

            let verdict = Self.verdict(Self.entry(session), holder, file: file, startedWithoutFile: keeper.startedWithoutFile)

            switch verdict {
            case .leave:
                break

            case .adopt:
                if let process {
                    adopted.append(process)
                }

            case .endSession:
                if let session, let event = changed.end(session: session.id) {
                    events.append(event)
                }

            case .closeSession:
                if let session, let event = changed.remove(session: session.id) {
                    events.append(event)
                }

            case .restartSession:
                if let session, let process, let event = changed.restart(session: session.id) {
                    events.append(event)
                    adopted.append(process)
                }

            case .endHolder:
                if let process {
                    ended.append(process)
                }

            case .spareHolder:
                if let process, spared.insert(process).inserted {
                    log.error("A holder that the catalog does not have runs, process \(process.pid) on \(socket): it is left running, because the catalog started without a file")
                }
            }

            if Self.removesSocket(holder, file: file) {
                log.notice("The socket \(socket) was left by a session that is gone, and is removed")
                unlink(socket)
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
    }

    /// What the catalog has of a session.
    nonisolated static func entry(_ session: CatalogSession?) -> Entry {
        guard let session else {
            return .none
        }

        guard session.state == .running else {
            return .ended
        }

        return session.workspace == nil ? .runningUnfiled : .running
    }

    private func holder(at socket: String, _ process: HolderProcess?, now: UInt64) -> Holder {
        if holders.starting.contains(socket) {
            return .starting
        }

        guard let process else {
            return .none
        }

        return process.age(at: now) < holders.grace ? .young : .settled
    }

    /// The sockets in the sessions' folder named as a session's socket is, a UUID,
    /// each with whether it was made within the grace. The agent's own socket and
    /// the daemons' are named otherwise.
    private func socketFiles(at now: UInt64) -> [String: Bool] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: holders.folder)) ?? []
        var files: [String: Bool] = [:]

        for name in names where UUID(uuidString: name)?.uuidString == name {
            let path = holders.folder + "/" + name
            var status = stat()

            guard lstat(path, &status) == 0, status.st_mode & S_IFMT == S_IFSOCK else {
                continue
            }

            let made = UInt64(max(status.st_mtimespec.tv_sec, 0)) * 1_000_000 + UInt64(max(status.st_mtimespec.tv_nsec, 0) / 1000)
            let age = Duration.microseconds(now > made ? now - made : 0)

            files[path] = age < holders.grace
        }

        return files
    }
}
