//
//  Holders+Looking.swift
//  Zutto Agent
//

import ZuttoRelay

// What the reconciler asks of the holders when it looks (`CatalogReconciler`): what
// is known of a socket, whether a holder was seen to end or runs this agent's
// program or another copy's, and the holders it adopts. The keeper asks the same of
// the holder of a session, for its facts (`isOutdated`).

extension Holders {
    /// What the agent knows of a socket's holder, for a look.
    enum Known: Equatable {
        case starting
        case running(HolderProcess)
        case ending(HolderProcess)
    }

    /// What is known of a socket's holder, or `nil` for nothing.
    func known(at socket: String) -> Known? {
        switch records[socket]?.phase {
        case .starting:
            .starting

        case .running(let watch):
            .running(watch.holder)

        case .ending(let watch):
            .ending(watch.holder)

        case nil:
            nil
        }
    }

    /// The sockets of which something is known.
    var knownSockets: [String] {
        records.filter { $0.value.phase != nil }.map(\.key)
    }

    /// Whether a holder was seen to end.
    func isGone(_ holder: HolderProcess) -> Bool {
        records[holder.socket]?.ended == holder
    }

    /// Whether a holder runs this agent's program (`HolderKinship`).
    func isOwn(_ holder: HolderProcess) -> Bool {
        kinship.isOwn(holder)
    }

    func isOutdated(at socket: String) -> Bool {
        holder(at: socket).map { !isOwn($0) } ?? false
    }

    /// Whether a holder runs the program of a copy of the agent beside this one's,
    /// its own among them: an older copy's, whose daemon handed the catalog over.
    /// The agent inside an app is no copy.
    func isCopy(_ holder: HolderProcess) -> Bool {
        copy(of: holder) != nil
    }

    /// The build of the copy whose program a holder runs, the name of its folder
    /// among the copies, or `nil` for a holder of no copy beside this one's.
    func copy(of holder: HolderProcess) -> String? {
        kinship.copy(of: holder)
    }

    /// Whether a program is the agent of a copy beside the one of a program
    /// (`CopyKinship.copy(of:besideCopyOf:)`).
    nonisolated static func isCopy(_ program: String, besideCopyOf own: String) -> Bool {
        CopyKinship.copy(of: program, besideCopyOf: own) != nil
    }

    /// Forgets the holders seen to end that the system no longer lists.
    func forgetGone(listed: [HolderProcess]) {
        for (socket, record) in records where record.phase == nil {
            if let ended = record.ended, listed.contains(ended) {
                continue
            }

            records[socket] = nil
        }
    }

    /// Watches a holder a daemon before this one started, unless the socket's
    /// holder is known already: a live one's watch is never replaced.
    func adopt(_ holder: HolderProcess) {
        guard records[holder.socket]?.phase == nil else {
            return
        }

        log.notice("The holder of \(holder.socket), process \(holder.pid), is adopted")
        records[holder.socket, default: HolderRecord()].phase = .running(watch(holder))
        watchStatus(of: holder)
    }
}
