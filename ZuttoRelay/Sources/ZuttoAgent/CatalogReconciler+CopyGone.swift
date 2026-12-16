//
//  CatalogReconciler+CopyGone.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// Whether another copy's daemon is gone, so that the holders of that copy that the
// catalog does not have are this agent's to end: nothing on its socket and no
// process of its program as a daemon, found so by two looks a while apart.

extension CatalogReconciler {
    /// Whether the daemon of another copy is gone: nothing listens on its socket
    /// beside this daemon's (`socketIsGone`), and no process runs that copy's
    /// program as a daemon.
    static func daemonIsGone(ofCopy build: String, besideDaemon daemon: String, program: String) -> Bool {
        socketIsGone(at: DaemonSocket.path(ofCopy: build, besideDaemon: daemon)) && !ProgramProcesses.isDaemonRunning(program)
    }

    /// Whether nothing listens on a socket: nothing is at the path, or a file is
    /// left that nobody listens on (`SessionSocketError.noSession`). Whatever else
    /// keeps a connection from being made, a socket that takes none now (EAGAIN), no
    /// descriptor left, no right to it, says nothing of that, and counts as one that
    /// listens. A daemon whose queue is full is refused as one that is not there on
    /// this Mac (ECONNREFUSED): `daemonIsGone` asks the processes too, and a look
    /// counts nothing as gone alone. Connecting takes no time on this Mac.
    static func socketIsGone(at path: String) -> Bool {
        do throws(SessionSocketError) {
            close(try SessionSocket.connect(to: path))

            return false
        } catch {
            if case .noSession = error {
                return true
            }

            return false
        }
    }

    /// Whether another copy's daemon counts as gone at a look, and when it was first
    /// found gone after it: only when two looks at least `after` apart found it
    /// gone, and none between them found it there.
    ///
    /// | Found gone now | Found gone first | Counts as gone |
    /// |---|---|---|
    /// | no | | no, and forgotten |
    /// | yes | never | no, and remembered from now |
    /// | yes | less than `after` ago | no |
    /// | yes | `after` ago or more | yes |
    nonisolated static func copyCountsAsGone(isGoneNow: Bool, since: UInt64?, now: UInt64, after: Duration) -> (counts: Bool, since: UInt64?) {
        guard isGoneNow else {
            return (false, nil)
        }

        guard let since else {
            return (false, now)
        }

        return (Duration.microseconds(now > since ? now - since : 0) >= after, since)
    }
}
