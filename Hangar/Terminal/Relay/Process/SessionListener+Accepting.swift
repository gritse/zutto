//
//  SessionListener+Accepting.swift
//  Hangar
//

import Foundation

// Taking the connections that wait on a session's socket: the next one, whose it is,
// and what is done when none can be taken.

extension SessionListener {
    /// What became of asking for the next connection that waits.
    enum Accepted {
        case connection(Int32)

        /// None waits.
        case none

        /// Accepting failed, with this `errno`, and would fail again.
        case failed(Int32)
    }

    /// The next connection that waits, if one does.
    func accept(on listening: Int32) -> Accepted {
        while true {
            let descriptor = Platform.accept(listening)

            if descriptor >= 0 {
                return .connection(descriptor)
            }

            switch errno {
            case EAGAIN:
                return .none

            // A connection that went before it was accepted: the next one is tried.
            case EINTR, ECONNABORTED:
                continue

            case let code:
                return .failed(code)
            }
        }
    }

    /// Accepting failed in a way that the next try would too, as with no descriptor
    /// left. The connection that waits stays in the queue, and the watch would go
    /// on saying that one waits: it is told to stop, and the log says so, once. The
    /// next look at the socket (`restoreIfLost`) has it say so again.
    func stopWatching(_ bound: inout Bound?, after code: Int32) {
        guard bound?.isWatching == true else {
            return
        }

        bound?.isWatching = false
        bound?.watch.whenReadable(nil)

        log.error("A connection could not be accepted, and none is taken for now: \(String(cString: strerror(code)))")
    }

    func watchAgain(_ bound: inout Bound?) {
        guard let listening = bound, !listening.isWatching else {
            return
        }

        bound?.isWatching = true
        Self.tell(waiting, whenReadable: listening.watch)
    }

    /// Whether a connection comes from a process of this user. The folder keeps
    /// others out already. This holds also when its mode was changed meanwhile.
    ///
    /// Of a connection whose other end is closed already and left nothing to read,
    /// nobody is named (`Platform.peer`). That is what whoever only asked whether a
    /// session listens leaves behind, as `start` does on a socket that is in use:
    /// it is not served, so it takes the session from nobody.
    func isOurs(_ descriptor: Int32) -> Bool {
        guard let peer = SessionSocket.peer(of: descriptor) else {
            log.notice("A connection was gone before it was taken, and is not served")

            return false
        }

        guard peer.uid == getuid() else {
            log.error("A connection of user \(peer.uid) was refused")

            return false
        }

        return true
    }
}
