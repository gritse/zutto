//
//  SessionListener+Binding.swift
//  Hangar
//

import Darwin
import Foundation

// Binding a session's socket: its folder, what is at the path already, and the socket
// itself.
//
// The socket is bound under another name in the same folder and given its own name
// once it listens. A socket that is bound and does not listen yet refuses whoever
// connects, which is what a socket that a dead session left behind does: an app that
// looked for the session in that moment would take it for gone, remove the file, and
// start a second session beside it. With the name given last, whoever finds the file
// finds a session that listens.

extension SessionListener {
    /// How many connections may wait to be accepted.
    private static let backlog: Int32 = 8

    /// What only the person may do with the folder, and nobody else anything.
    private static let folderMode: mode_t = 0o700

    /// What only the person may do with the socket.
    private static let socketMode: mode_t = 0o600

    /// Makes the folder, binds a socket, has it listen, and puts it at the path.
    static func bind(
        at path: String,
        telling waiting: AsyncStream<Void>.Continuation
    ) throws(SessionSocketError) -> Bound {
        _ = try SessionSocket.address(for: path)

        try prepareFolder(of: path)
        try clear(path)

        let descriptor = try SessionSocket.make()

        do throws(SessionSocketError) {
            try listen(on: descriptor, puttingTheSocketAt: path)

            let file = try fileStatus(of: path)
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)

            watch(handle, telling: waiting)

            return Bound(handle: handle, descriptor: descriptor, device: file.st_dev, inode: file.st_ino)
        } catch {
            Darwin.close(descriptor)

            throw error
        }
    }

    /// Has the handle say when a connection waits. It only says so: the connection
    /// is accepted where the shell is started.
    static func watch(_ handle: FileHandle, telling waiting: AsyncStream<Void>.Continuation) {
        handle.readabilityHandler = { _ in
            waiting.yield()
        }
    }

    /// Whether the file at the path is the socket that was bound.
    static func isStill(_ bound: Bound, at path: String) -> Bool {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return false
        }

        return status.st_mode & S_IFMT == S_IFSOCK && status.st_dev == bound.device && status.st_ino == bound.inode
    }

    /// Stops listening on a socket that is no longer the one at the path, or no
    /// longer wanted.
    static func retire(_ bound: Bound) {
        bound.handle.readabilityHandler = nil

        try? bound.handle.close()
    }

    // MARK: The socket

    /// Binds the descriptor under a name of its own beside the path, has it listen,
    /// and only then gives it the path's name. Whatever goes wrong, no file of this
    /// try is left.
    private static func listen(on descriptor: Int32, puttingTheSocketAt path: String) throws(SessionSocketError) {
        // A path so long that no other name fits beside it is bound in place.
        guard let temporary = temporaryPath(beside: path) else {
            try bindAndListen(descriptor, at: path)

            return
        }

        // What an earlier process of this number left there, if it died in between.
        unlink(temporary)

        try bindAndListen(descriptor, at: temporary)

        guard rename(temporary, path) == 0 else {
            let code = errno

            unlink(temporary)

            throw .failed(call: "rename", errno: code)
        }
    }

    /// Binds the descriptor to a path, for this user alone, and has it listen
    /// without blocking. A file that was made and cannot be listened on is removed.
    private static func bindAndListen(_ descriptor: Int32, at path: String) throws(SessionSocketError) {
        let address = try SessionSocket.address(for: path)

        let isBound = SessionSocket.withAddress(address) { address, length in
            Darwin.bind(descriptor, address, length) == 0
        }

        guard isBound else {
            throw .failed(call: "bind", errno: errno)
        }

        do throws(SessionSocketError) {
            guard chmod(path, socketMode) == 0 else {
                throw .failed(call: "chmod", errno: errno)
            }

            guard DescriptorFlags.setNonBlocking(descriptor) else {
                throw .failed(call: "fcntl", errno: errno)
            }

            guard Darwin.listen(descriptor, backlog) == 0 else {
                throw .failed(call: "listen", errno: errno)
            }
        } catch {
            // The file is this try's own: `bind` made it.
            unlink(path)

            throw error
        }
    }

    /// A name in the socket's folder for the socket until it listens: this process's
    /// number behind a dot, which no session's socket is named. `nil` when the path
    /// would not fit an address.
    private static func temporaryPath(beside path: String) -> String? {
        let folder = (path as NSString).deletingLastPathComponent
        let temporary = folder + "/." + String(getpid())

        guard temporary.utf8.count <= SessionSocket.maxPathLength, temporary != path else {
            return nil
        }

        return temporary
    }

    // MARK: The folder, and what is at the path

    /// Makes the socket's folder when it is missing, for this user alone. A folder
    /// that is there has to be this user's, and nobody else's to use: it is refused
    /// otherwise, and never changed. Whoever points a session at a folder of their
    /// own does not find its mode changed by that.
    private static func prepareFolder(of path: String) throws(SessionSocketError) {
        let folder = (path as NSString).deletingLastPathComponent

        if mkdir(folder, folderMode) == 0 {
            return
        }

        guard errno == EEXIST else {
            throw .failed(call: "mkdir", errno: errno)
        }

        // Not followed: a link to somewhere else is not a folder of ours.
        let status = try fileStatus(of: folder)

        guard status.st_mode & S_IFMT == S_IFDIR, status.st_uid == getuid() else {
            throw .folderNotOurs
        }

        guard status.st_mode & (S_IRWXG | S_IRWXO) == 0 else {
            throw .folderOpenToOthers
        }
    }

    /// Makes room at the path. What is there is connected to first. A session that
    /// listens is left alone. What nobody listens on, the socket a session that is
    /// gone left behind or a file that is no socket, is removed. Anything else that
    /// keeps a connection from being made is no reason to remove what is there.
    private static func clear(_ path: String) throws(SessionSocketError) {
        var status = stat()

        guard lstat(path, &status) == 0 else {
            return
        }

        do throws(SessionSocketError) {
            Darwin.close(try SessionSocket.connect(to: path))
        } catch .noSession(let code) {
            if code != ENOENT {
                unlink(path)
            }

            return
        } catch {
            throw error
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
}
