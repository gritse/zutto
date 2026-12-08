//
//  CatalogReconciler+Facts.swift
//  Hangar Agent
//

import Darwin
import Foundation
import HangarRelay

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
        let now = HolderProcess.now()
        let filed = Set(catalog.sessions.map(\.socket))

        // Another copy's holder is the agent's only for a session the catalog has:
        // one of a daemon before the catalog's, or nobody's, is left as it is until
        // the old local sessions are gone (0.6, step 8), and counted in the log.
        let agents = listed.filter { holders.isOwn($0) || holders.isCopy($0) && filed.contains($0.socket) }
        let unknownCopies = listed.filter { !holders.isOwn($0) && holders.isCopy($0) && !filed.contains($0.socket) }

        if !unknownCopies.isEmpty {
            log.notice("\(unknownCopies.count) holders of other copies of the agent that the catalog does not have are left alone: \(unknownCopies.map(\.pid))")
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
                file = Duration.microseconds(now > made ? now - made : 0) < holders.grace ? .young : .stale
            } else {
                file = .none
            }

            return Place(socket: socket, session: session, entry: Self.entry(session), holder: holder, process: process, file: file)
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

            files[path] = UInt64(max(status.st_mtimespec.tv_sec, 0)) * 1_000_000 + UInt64(max(status.st_mtimespec.tv_nsec, 0) / 1000)
        }

        return files
    }
}
