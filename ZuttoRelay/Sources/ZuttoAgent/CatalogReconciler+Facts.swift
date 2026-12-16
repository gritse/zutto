//
//  CatalogReconciler+Facts.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// What a look reads before it decides anything: for each socket that the catalog,
// the holders or the sessions' folder has, the catalog's entry, the holder that is
// the agent's, and whether the socket's file is served, young or left behind. A
// holder is the agent's when it runs this agent's program, or another copy's for a
// session the catalog has: the holders of the copy that handed the catalog over.

extension CatalogReconciler {
    /// One socket, as a look found it.
    struct Place {
        let socket: String
        let session: CatalogSession?
        let entry: Entry
        let holder: Holder

        /// The holder of the agent's that serves it, when there is one.
        let process: HolderProcess?

        let file: SocketFile
    }

    /// Every socket there is something of, in order, or `nil` when what runs or
    /// what the folder has cannot be told.
    func places() -> [Place]? {
        guard let listed = scan(holders.folder), let files = socketFiles() else {
            return nil
        }

        holders.forgetGone(listed: listed)

        let catalog = keeper.catalog
        // A holder's age is counted as the system counts its start; a file's, and
        // how long a copy's daemon was gone, by the wall clock.
        let now = HolderProcess.now()
        let time = Self.wallClock()
        let filed = Set(catalog.sessions.map(\.socket))

        var counted: [String: Bool] = [:]

        // Another copy's holder that the catalog does not have is its daemon's
        // while that daemon is not found gone by two looks a while apart, and an
        // orphan once it is.
        let agents = listed.filter { holder in
            let copy = holders.isOwn(holder) ? nil : holders.copy(of: holder)

            return Self.isTheAgents(isOwn: holders.isOwn(holder), copy: copy, isFiled: filed.contains(holder.socket)) { build in
                if let counts = counted[build] {
                    return !counts
                }

                let decided = Self.copyCountsAsGone(isGoneNow: copyDaemonIsGone(holder, build), since: copyGoneSince[build], now: time, after: copyGoneAfter)

                copyGoneSince[build] = decided.since
                counted[build] = decided.counts

                return !decided.counts
            }
        }

        // A copy no holder of which was looked at starts again from its first look.
        copyGoneSince = copyGoneSince.filter { counted[$0.key] != nil }

        let leftToCopies = listed.filter { !agents.contains($0) && holders.copy(of: $0) != nil }

        if !leftToCopies.isEmpty {
            log.notice("\(leftToCopies.count) holders of other copies of the agent that the catalog does not have are left to their daemons: \(leftToCopies.map(\.pid))")
        }

        let own = agents.filter { !holders.isGone($0) }
        let others = Set(listed.filter { !agents.contains($0) }.map(\.socket))
        let sockets = Set(filed.union(listed.map(\.socket)).union(files.keys).union(holders.knownSockets))

        return sockets.sorted().map { socket in
            let session = catalog.sessions.first { $0.socket == socket }
            let (holder, process) = holder(at: socket, own: own.filter { $0.socket == socket }, now: now)
            let file: SocketFile

            if holder != .none || others.contains(socket) {
                file = .inUse
            } else if let made = files[socket] {
                file = Duration.microseconds(time > made ? time - made : 0) < holders.grace ? .young : .stale
            } else {
                file = .none
            }

            return Place(socket: socket, session: session, entry: Self.entry(session), holder: holder, process: process, file: file)
        }
    }

    /// Whether a holder is the agent's to keep in step with the catalog: adopted,
    /// ended, or watched. Ending one of another program's is never asked here: the
    /// holders listed are this user's, with the words of a session, in the
    /// sessions' folder (`ProgramProcesses.holders(inside:)`).
    ///
    /// | Its program | The catalog has its socket | Its copy's daemon | The agent's |
    /// |---|---|---|---|
    /// | this agent's | | | yes |
    /// | another copy's | yes | | yes, adopted |
    /// | another copy's | no | there, or gone for one look only | no: its daemon's, from before the catalog |
    /// | another copy's | no | gone, at two looks a while apart (`copyCountsAsGone`) | yes: an orphan, which the verdict ends |
    /// | no copy's: the agent in an app, another program | | | no |
    ///
    /// - Parameters:
    ///   - copy: The build of the copy whose program it runs, for one of another
    ///     copy beside this one's.
    ///   - copyDaemonAnswers: Whether that copy's daemon counts as there.
    nonisolated static func isTheAgents(isOwn: Bool, copy: String?, isFiled: Bool, copyDaemonAnswers: (String) -> Bool) -> Bool {
        if isOwn {
            return true
        }

        guard let copy else {
            return false
        }

        return isFiled || !copyDaemonAnswers(copy)
    }

    /// What the catalog has of a session.
    nonisolated static func entry(_ session: CatalogSession?) -> Entry {
        guard let session else {
            return .none
        }

        return session.state == .running ? .running : .ended
    }

    /// The holder of this agent's at a socket: the one it watches while it runs,
    /// also when the system's list missed it, or else the newest it found.
    private func holder(at socket: String, own: [HolderProcess], now: UInt64) -> (Holder, HolderProcess?) {
        var process = own.max { $0.started < $1.started }

        switch holders.known(at: socket) {
        case .starting:
            return (.starting, nil)

        case .ending(let ending):
            return (.ending, ending)

        case .running(let watched) where own.contains(watched) || watched.runs:
            process = watched

        case .running, nil:
            break
        }

        guard let process else {
            return (.none, nil)
        }

        return (process.age(at: now) < holders.grace ? .young : .settled, process)
    }

    /// Now by the wall clock, in microseconds since 1970, as a file's time is said.
    private nonisolated static func wallClock() -> UInt64 {
        var now = timespec()

        clock_gettime(CLOCK_REALTIME, &now)

        return UInt64(now.tv_sec) * 1_000_000 + UInt64(now.tv_nsec / 1000)
    }

    /// The sockets in the sessions' folder named as a session's socket is, a UUID,
    /// each with when it was made (its file's time, in microseconds since 1970), or
    /// `nil` when the folder is there and cannot be read. The agent's own socket and the daemons'
    /// are named otherwise.
    private func socketFiles() -> [String: UInt64]? {
        let folder = holders.folder
        let names: [String]

        do {
            names = try FileManager.default.contentsOfDirectory(atPath: folder)
        } catch {
            return FileManager.default.fileExists(atPath: folder) ? nil : [:]
        }

        var files: [String: UInt64] = [:]

        for name in names where UUID(uuidString: name)?.uuidString == name {
            let path = SessionFolder.socket(named: name, in: folder)
            var status = stat()

            guard lstat(path, &status) == 0, status.st_mode & S_IFMT == S_IFSOCK else {
                continue
            }

            files[path] = Platform.modified(status)
        }

        return files
    }
}
