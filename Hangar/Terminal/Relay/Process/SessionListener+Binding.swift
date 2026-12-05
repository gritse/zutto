//
//  SessionListener+Binding.swift
//  Hangar
//

import Foundation

// Binding a session's socket: its folder, what is at the path already, and the socket
// itself.
//
// The socket is bound under another name in the same folder and given its own name
// once it listens. A socket that is bound and does not listen yet refuses whoever
// connects, which is what a socket that a dead session left behind does: an app that
// looked for the session in that moment would take it for gone, remove the file, and
// start a second session beside it. With the name given last, whoever finds the file
// finds a session that listens. The name is given only if nothing has it: of two
// sessions that are started for one path at once, one listens there and the other
// finds the path in use.

extension SessionListener {
    /// How many connections may wait to be accepted.
    private static let backlog: Int32 = 8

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
            let watch = DescriptorWatch(descriptor)

            tell(waiting, whenReadable: watch)

            return Bound(
                watch: watch,
                descriptor: descriptor,
                device: file.st_dev,
                inode: file.st_ino,
                folderHold: Platform.holdAgainstCleaners(SessionSocket.folder(of: path))
            )
        } catch {
            Platform.close(descriptor)

            throw error
        }
    }

    /// Has the watch say when a connection waits. It only says so: the connection
    /// is accepted where the shell is started.
    static func tell(_ waiting: AsyncStream<Void>.Continuation, whenReadable watch: DescriptorWatch) {
        watch.whenReadable {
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
        bound.watch.whenReadable(nil)
        bound.watch.close()

        if let hold = bound.folderHold {
            Platform.close(hold)
        }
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
        try put(temporary, at: path)
    }

    /// Gives a socket that listens under another name the path's name, unless
    /// something is at the path by now: another session that was started for the
    /// same path at the same moment got there first, and is left alone. A plain
    /// rename would take its place, and that session, which listens, could never be
    /// found again. The other name is gone afterwards either way. How a name is
    /// given only if nothing has it differs between systems (`Platform`).
    static func put(_ temporary: String, at path: String) throws(SessionSocketError) {
        guard let code = Platform.name(temporary, asUnused: path) else {
            return
        }

        unlink(temporary)

        throw code == EEXIST ? .inUse : .failed(call: Platform.namingCall, errno: code)
    }

    /// Binds the descriptor to a path, for this user alone, and has it listen
    /// without blocking. A file that was made and cannot be listened on is removed.
    private static func bindAndListen(_ descriptor: Int32, at path: String) throws(SessionSocketError) {
        let address = try SessionSocket.address(for: path)

        let isBound = SessionSocket.withAddress(address) { address, length in
            Platform.bind(descriptor, address, length) == 0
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

            guard Platform.listen(descriptor, backlog) == 0 else {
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
        let folder = SessionSocket.folder(of: path)
        let temporary = folder + "/." + String(getpid())

        guard temporary.utf8.count <= SessionSocket.maxPathLength, temporary != path else {
            return nil
        }

        return temporary
    }
}
