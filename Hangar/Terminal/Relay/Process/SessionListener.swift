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
nonisolated final class SessionListener: Sendable {
    /// The socket as it is bound now.
    private struct Bound {
        /// Says when a connection waits, and closes the descriptor.
        let handle: FileHandle

        let descriptor: Int32

        /// Which file the socket is, to tell whether the one at the path is still it.
        let device: dev_t
        let inode: ino_t
    }

    /// The socket's path.
    let path: String

    /// Yields when a connection may be waiting. More than one may be, and none: whoever
    /// reads this takes what `acceptWaiting` returns.
    let readable: AsyncStream<Void>

    private let waiting: AsyncStream<Void>.Continuation
    private let bound: Mutex<Bound?>
    private let log: SessionLog

    /// How many connections may wait to be accepted.
    private static let backlog: Int32 = 8

    /// What only the person may do with the folder, and nobody else anything.
    private static let folderMode: mode_t = 0o700

    /// What only the person may do with the socket.
    private static let socketMode: mode_t = 0o600

    /// Binds a socket at the path and listens on it.
    ///
    /// The folder is made when it is missing, for this user alone. A file that is at
    /// the path already is connected to first: a connection means that a session
    /// listens there, and it is left alone. Anything else there is what a session that
    /// is gone left behind, and is replaced.
    ///
    /// - Throws: `SessionSocketError`: the path is too long, a session listens there,
    ///   the folder is somebody else's, or a system call failed.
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
            guard let bound else {
                return []
            }

            var accepted: [Int32] = []

            while let descriptor = accept(on: bound.descriptor) {
                DescriptorFlags.setCloseOnExec(descriptor)

                guard isOurs(descriptor) else {
                    Darwin.close(descriptor)

                    continue
                }

                SessionSocket.setBufferSizes(of: descriptor)
                accepted.append(descriptor)
            }

            return accepted
        }
    }

    /// Makes the socket again when its file is gone from the path, or is another
    /// file by now. The connections that are open are not touched.
    ///
    /// - Returns: Whether it was made again.
    @discardableResult
    func restoreIfLost() -> Bool {
        bound.withLock { bound in
            guard let old = bound, !Self.isStill(old, at: path) else {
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

    /// The next connection that waits, or `nil` when none does.
    private func accept(on listening: Int32) -> Int32? {
        while true {
            let descriptor = Darwin.accept(listening, nil, nil)

            if descriptor >= 0 {
                return descriptor
            }

            switch errno {
            case EAGAIN:
                return nil

            // A connection that went before it was accepted: the next one is tried.
            case EINTR, ECONNABORTED:
                continue

            case let code:
                log.error("A connection could not be accepted: \(String(cString: strerror(code)))")

                return nil
            }
        }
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

    // MARK: Binding

    /// Makes the folder, binds a socket at the path, and listens.
    private static func bind(
        at path: String,
        telling waiting: AsyncStream<Void>.Continuation
    ) throws(SessionSocketError) -> Bound {
        let address = try SessionSocket.address(for: path)

        try prepareFolder(of: path)
        try clear(path)

        let descriptor = try SessionSocket.make()

        do throws(SessionSocketError) {
            try listen(on: descriptor, at: path, address)

            let file = try fileStatus(of: path)
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)

            // Only says so: the connection is accepted where the shell is started.
            handle.readabilityHandler = { _ in
                waiting.yield()
            }

            return Bound(handle: handle, descriptor: descriptor, device: file.st_dev, inode: file.st_ino)
        } catch {
            Darwin.close(descriptor)

            throw error
        }
    }

    /// Binds the descriptor to the path, for this user alone, and listens on it
    /// without blocking.
    private static func listen(on descriptor: Int32, at path: String, _ address: sockaddr_un) throws(SessionSocketError) {
        let isBound = SessionSocket.withAddress(address) { address, length in
            Darwin.bind(descriptor, address, length) == 0
        }

        guard isBound else {
            throw .failed(call: "bind", errno: errno)
        }

        guard chmod(path, socketMode) == 0 else {
            throw .failed(call: "chmod", errno: errno)
        }

        guard DescriptorFlags.setNonBlocking(descriptor) else {
            throw .failed(call: "fcntl", errno: errno)
        }

        guard Darwin.listen(descriptor, backlog) == 0 else {
            throw .failed(call: "listen", errno: errno)
        }
    }

    /// Makes the socket's folder when it is missing, and sees that it is a folder of
    /// this user's that nobody else can use.
    private static func prepareFolder(of path: String) throws(SessionSocketError) {
        let folder = (path as NSString).deletingLastPathComponent

        guard mkdir(folder, folderMode) == 0 || errno == EEXIST else {
            throw .failed(call: "mkdir", errno: errno)
        }

        // Not followed: a link to somewhere else is not a folder of ours.
        let status = try fileStatus(of: folder)

        guard status.st_mode & S_IFMT == S_IFDIR, status.st_uid == getuid() else {
            throw .folderNotOurs
        }

        guard status.st_mode & (S_IRWXG | S_IRWXO) != 0 else {
            return
        }

        guard chmod(folder, folderMode) == 0 else {
            throw .failed(call: "chmod", errno: errno)
        }
    }

    /// Makes room at the path. What is there is connected to first: a session that
    /// listens is left alone, and anything else is removed.
    private static func clear(_ path: String) throws(SessionSocketError) {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return
        }

        do throws(SessionSocketError) {
            Darwin.close(try SessionSocket.connect(to: path))
        } catch {
            unlink(path)

            return
        }

        throw .inUse
    }

    /// What the file at a path is, without following a link.
    private static func fileStatus(of path: String) throws(SessionSocketError) -> stat {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            throw .failed(call: "lstat", errno: errno)
        }

        return status
    }

    /// Whether the file at the path is the socket that was bound.
    private static func isStill(_ bound: Bound, at path: String) -> Bool {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return false
        }

        return status.st_mode & S_IFMT == S_IFSOCK && status.st_dev == bound.device && status.st_ino == bound.inode
    }

    /// Stops listening on a socket that is no longer the one at the path, or no
    /// longer wanted.
    private static func retire(_ bound: Bound) {
        bound.handle.readabilityHandler = nil

        try? bound.handle.close()
    }
}
