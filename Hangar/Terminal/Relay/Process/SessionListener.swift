//
//  SessionListener.swift
//  Hangar
//

import Darwin
import Foundation
import Synchronization

/// The Unix socket a session listens on: its folder, the binding, the connections that
/// wait to be taken, and making the socket again when its file is gone.
///
/// ```
/// window ── connect ──► socket file ──► listening descriptor ── accept ──► connection
/// ```
///
/// Nothing here waits. The listening descriptor does not block, and `FileHandle` says
/// when a connection waits (`readable`), as it says when a transport has something to
/// read. That is all its handler does. A connection is accepted by whoever reads
/// `readable`, in the actor where the session's shell is started
/// (`SessionServer.withoutForking`): a descriptor that `accept` returns is not closed
/// when a program is started until it is told to be, and no shell may be started in
/// between, or it would hold the connection. `restoreIfLost` is called there for the
/// same reason: it makes a socket.
///
/// The socket's file can go while the session runs: a tool that cleans temporary
/// folders deletes it, or the person does. The connections that are open stay, but no
/// window finds the session any more, and the app would start a second one beside it.
/// So the session looks, with `restoreIfLost`, and makes its socket again.
///
/// How a socket is bound, and what is asked of its folder, is in
/// `SessionListener+Binding.swift`, which is why what that file uses here is not
/// private.
nonisolated final class SessionListener: Sendable {
    /// The socket as it is bound now.
    struct Bound {
        /// Says when a connection waits, and closes the descriptor.
        let handle: FileHandle

        let descriptor: Int32

        /// Which file the socket is, to tell whether the one at the path is still it.
        let device: dev_t
        let inode: ino_t

        /// Whether the handle says when a connection waits. It is told to stop when
        /// accepting fails for good, as with no descriptor left: a connection that
        /// waits and cannot be taken would have it say so without end.
        var isWatching = true
    }

    /// What became of asking for the next connection that waits.
    private enum Accepted {
        case connection(Int32)

        /// None waits.
        case none

        /// Accepting failed, with this `errno`, and would fail again.
        case failed(Int32)
    }

    /// The socket's path.
    let path: String

    /// Yields when a connection may be waiting. More than one may be, and none: whoever
    /// reads this takes what `acceptWaiting` returns.
    let readable: AsyncStream<Void>

    private let waiting: AsyncStream<Void>.Continuation
    private let bound: Mutex<Bound?>
    private let log: SessionLog

    /// Binds a socket at the path and listens on it.
    ///
    /// The folder is made when it is missing, for this user alone. One that is there
    /// has to be this user's alone already: it is never changed. A file that is at
    /// the path already is connected to first: a connection means that a session
    /// listens there, and it is left alone. What a session that is gone left behind
    /// is replaced.
    ///
    /// - Throws: `SessionSocketError`: the path is too long, a session listens there,
    ///   the folder is somebody else's or open to others, or a system call failed.
    init(path: String, log: SessionLog = .none) throws(SessionSocketError) {
        let (readable, waiting) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

        self.path = path
        self.readable = readable
        self.waiting = waiting
        self.log = log

        bound = Mutex(try Self.bind(at: path, telling: waiting))
    }

    /// Accepts the connections that wait, until none does.
    ///
    /// - Returns: Their descriptors, each closed when a program is started, and the
    ///   caller's from here on. A connection from another user's process is closed
    ///   and not among them.
    func acceptWaiting() -> [Int32] {
        bound.withLock { bound in
            guard let listening = bound else {
                return []
            }

            var accepted: [Int32] = []

            while true {
                switch accept(on: listening.descriptor) {
                case .connection(let descriptor):
                    DescriptorFlags.setCloseOnExec(descriptor)

                    guard isOurs(descriptor) else {
                        Darwin.close(descriptor)

                        continue
                    }

                    SessionSocket.setBufferSizes(of: descriptor)
                    accepted.append(descriptor)

                case .none:
                    return accepted

                case .failed(let code):
                    stopWatching(&bound, after: code)

                    return accepted
                }
            }
        }
    }

    /// Makes the socket again when its file is gone from the path, or is another
    /// file by now. The connections that are open are not touched. A socket that is
    /// still there, and had stopped saying when a connection waits, says so again.
    ///
    /// - Returns: Whether it was made again.
    @discardableResult
    func restoreIfLost() -> Bool {
        bound.withLock { bound in
            guard let old = bound else {
                return false
            }

            guard !Self.isStill(old, at: path) else {
                watchAgain(&bound)

                return false
            }

            do throws(SessionSocketError) {
                bound = try Self.bind(at: path, telling: waiting)
            } catch {
                log.error("The socket was gone and could not be made again: \(error.message)")

                return false
            }

            Self.retire(old)
            log.notice("The socket was gone and is made again")

            return true
        }
    }

    /// Stops listening, and removes the socket's file if it is still this listener's.
    /// The connections that were accepted are not touched. `readable` ends.
    func close() {
        let old = bound.withLock { bound in
            let old = bound

            bound = nil

            return old
        }

        waiting.finish()

        guard let old else {
            return
        }

        if Self.isStill(old, at: path) {
            unlink(path)
        }

        Self.retire(old)
    }

    // MARK: Accepting

    /// The next connection that waits, if one does.
    private func accept(on listening: Int32) -> Accepted {
        while true {
            let descriptor = Darwin.accept(listening, nil, nil)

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
    /// left. The connection that waits stays in the queue, and the handle would go
    /// on saying that one waits: it is told to stop, and the log says so, once. The
    /// next look at the socket (`restoreIfLost`) has it say so again.
    private func stopWatching(_ bound: inout Bound?, after code: Int32) {
        guard bound?.isWatching == true else {
            return
        }

        bound?.isWatching = false
        bound?.handle.readabilityHandler = nil

        log.error("A connection could not be accepted, and none is taken for now: \(String(cString: strerror(code)))")
    }

    private func watchAgain(_ bound: inout Bound?) {
        guard let listening = bound, !listening.isWatching else {
            return
        }

        bound?.isWatching = true
        Self.watch(listening.handle, telling: waiting)
    }

    /// Whether a connection comes from a process of this user. The folder keeps
    /// others out already. This holds also when its mode was changed meanwhile.
    ///
    /// Of a connection whose other end is closed already, the system says nothing.
    /// That is what whoever only asked whether a session listens leaves behind, as
    /// `start` does on a socket that is in use: it is not served, so it takes the
    /// session from nobody.
    private func isOurs(_ descriptor: Int32) -> Bool {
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
