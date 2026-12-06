//
//  SessionListener.swift
//  Hangar
//

import Foundation
import Synchronization

/// The Unix socket a session listens on: its folder, the binding, the connections that
/// wait to be taken, and making the socket again when its file is gone.
///
/// ```
/// window ── connect ──► socket file ──► listening descriptor ── accept ──► connection
/// ```
///
/// Nothing here waits. The listening descriptor does not block, and a watch on it
/// says when a connection waits (`readable`), as one says when a transport has
/// something to read (`DescriptorWatch`). That is all its handler does. A connection is accepted by whoever reads
/// `readable`, in the actor where the session's shell is started
/// (`SessionServer.withoutForking`): a descriptor that `accept` returns is not closed
/// when a program is started until it is told to be, and no shell may be started in
/// between, or it would hold the connection. `restoreIfLost` is called there for the
/// same reason: it makes a socket.
///
/// The socket's file can go while the session runs: a tool that cleans temporary
/// folders deletes it, or the person does. The system's own cleaner is kept away
/// where it would take the socket of a session that runs for weeks, on Linux
/// (`Bound.folderHold`). That is no promise for every cleaner. The connections that are open stay, but no
/// window finds the session any more, and the app would start a second one beside it.
/// So the session looks, with `restoreIfLost`, and makes its socket again.
///
/// How a socket is bound is in `SessionListener+Binding.swift`, what is asked of its
/// folder and of what is at its path in `SessionListener+Folder.swift`, and how a
/// connection is accepted in `SessionListener+Accepting.swift`, which is why what
/// those files use here is not private.
///
/// The app's daemon listens the same way, on a socket of its own, for whoever asks
/// it to start a session: what it uses here is `public` for that.
public nonisolated final class SessionListener: Sendable {
    /// The socket as it is bound now.
    struct Bound {
        /// Says when a connection waits, and closes the descriptor.
        let watch: DescriptorWatch

        let descriptor: Int32

        /// Which file the socket is, to tell whether the one at the path is still it.
        let device: dev_t
        let inode: ino_t

        /// What keeps the system's cleaner of temporary files from the socket's
        /// folder for as long as this socket listens, where a system needs it
        /// (`FolderHold`). `nil` where none is needed, and where the folder could
        /// not be held: the next look at the socket tries again.
        var folderHold: FolderHold?

        /// Whether the watch says when a connection waits. It is told to stop when
        /// accepting fails for good, as with no descriptor left: a connection that
        /// waits and cannot be taken would have it say so without end.
        var isWatching = true

        /// Whether the log was told that this socket's file is gone and cannot be
        /// made again. A session looks every half minute for as long as it has no
        /// window, and says so once, not each time.
        var isKnownToBeLost = false
    }

    /// The socket's path.
    let path: String

    /// Yields when a connection may be waiting. More than one may be, and none: whoever
    /// reads this takes what `acceptWaiting` returns.
    public let readable: AsyncStream<Void>

    let waiting: AsyncStream<Void>.Continuation
    let bound: Mutex<Bound?>
    let log: SessionLog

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
    public init(path: String, log: SessionLog = .none) throws(SessionSocketError) {
        let (readable, waiting) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

        self.path = path
        self.readable = readable
        self.waiting = waiting
        self.log = log

        let bound = try Self.bind(at: path, telling: waiting)

        Self.noteIfUnheld(bound, in: log)

        self.bound = Mutex(bound)
    }

    /// Accepts the connections that wait, until none does.
    ///
    /// - Returns: Their descriptors, each closed when a program is started, and the
    ///   caller's from here on. A connection from another user's process is closed
    ///   and not among them.
    public func acceptWaiting() -> [Int32] {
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
                        Platform.close(descriptor)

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
    public func restoreIfLost() -> Bool {
        bound.withLock { bound in
            guard let old = bound else {
                return false
            }

            guard !Self.isStill(old, at: path) else {
                watchAgain(&bound)
                holdAgain(&bound)

                return false
            }

            do throws(SessionSocketError) {
                let new = try Self.bind(at: path, telling: waiting)

                Self.noteIfUnheld(new, in: log)

                bound = new
            } catch {
                if !old.isKnownToBeLost {
                    bound?.isKnownToBeLost = true
                    log.error("The socket was gone and could not be made again: \(error.message)")
                }

                return false
            }

            Self.retire(old)
            log.notice("The socket was gone and is made again")

            return true
        }
    }

    /// Stops listening, and removes the socket's file if it is still this listener's.
    /// The connections that were accepted are not touched. `readable` ends.
    public func close() {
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
}
