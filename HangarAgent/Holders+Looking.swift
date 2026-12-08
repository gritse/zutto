//
//  Holders+Looking.swift
//  Hangar Agent
//

import HangarRelay

// What the reconciler asks of the holders when it looks (`CatalogReconciler`): what
// is known of a socket, whether a holder was seen to end or runs this agent's
// program, and the holders it adopts.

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

    /// Whether a holder runs this agent's program.
    func isOwn(_ holder: HolderProcess) -> Bool {
        holder.executable == executable || ProgramProcesses.resolved(holder.executable) == executable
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
    }
}
