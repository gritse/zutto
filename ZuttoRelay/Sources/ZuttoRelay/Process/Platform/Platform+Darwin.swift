//
//  Platform+Darwin.swift
//  Zutto
//

#if canImport(Darwin)

import Darwin

// What `Platform` answers on macOS about descriptors and sockets. What it answers about
// a process and about where things are is in `Platform+DarwinSystem.swift`, and how a
// session's process is started in `Platform+DarwinSpawning.swift`.

nonisolated extension Platform {
    // MARK: Calls whose names a type here has taken

    public static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
        Darwin.read(descriptor, buffer, count)
    }

    public static func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int {
        Darwin.write(descriptor, buffer, count)
    }

    @discardableResult
    public static func close(_ descriptor: Int32) -> Int32 {
        Darwin.close(descriptor)
    }

    /// Makes a pipe whose ends no program that is started gets, and says whether it could:
    /// `ends` has the one to read from first. On macOS they are marked right after, which
    /// leaves a moment, but every program is started with
    /// `POSIX_SPAWN_CLOEXEC_DEFAULT`.
    public static func pipe(_ ends: inout [Int32]) -> Bool {
        guard Darwin.pipe(&ends) == 0 else {
            return false
        }

        return ends.allSatisfy { DescriptorFlags.setCloseOnExec($0) }
    }

    /// The next connection that waits on a listening socket, or -1.
    static func accept(_ listening: Int32) -> Int32 {
        Darwin.accept(listening, nil, nil)
    }

    /// Connects a socket. To a local socket that does not wait on macOS: a
    /// connection is taken at once, or refused, also when as many wait to be
    /// accepted as may.
    static func connect(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        Darwin.connect(descriptor, address, length)
    }

    static func bind(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        Darwin.bind(descriptor, address, length)
    }

    static func listen(_ descriptor: Int32, _ backlog: Int32) -> Int32 {
        Darwin.listen(descriptor, backlog)
    }

    // MARK: A socket

    /// A local stream socket, or -1. It is not closed when a program is started
    /// until it is told to be: macOS cannot make it so in one step.
    ///
    /// Writing to it once nobody reads at its other end sends this process no
    /// SIGPIPE, from the moment it is made, and a connection that is accepted on it
    /// has that from the socket that listens. Later is too late: of a connection
    /// whose other end has closed meanwhile, macOS refuses the option (`EINVAL`),
    /// and the first write to it ends a process that does not ignore the signal,
    /// as the app with its window does not.
    static func makeStreamSocket() -> Int32 {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        var on: Int32 = 1

        if descriptor >= 0 {
            setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        }

        return descriptor
    }

    /// A local socket's address without its path. macOS wants its length in it.
    static func emptyAddress() -> sockaddr_un {
        var address = sockaddr_un()

        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)

        return address
    }

    /// Who is at the other end of a connection, or `nil` when the system does not
    /// say, as it does not of an end that is closed already.
    static func peer(of descriptor: Int32) -> SessionPeer? {
        var pid: pid_t = 0
        var size = socklen_t(MemoryLayout<pid_t>.size)

        guard getsockopt(descriptor, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0 else {
            return nil
        }

        var uid: uid_t = 0
        var gid: gid_t = 0

        guard getpeereid(descriptor, &uid, &gid) == 0 else {
            return nil
        }

        return SessionPeer(pid: pid, uid: uid)
    }

    /// Asks whether something listens on the socket at a path, by connecting to it
    /// and closing at once. macOS drops such a connection from the listener's queue,
    /// or names nobody at its other end once it is accepted, so the session that
    /// listens does not serve it.
    ///
    /// - Throws: `.noSession` when nothing listens there, and whatever else kept the
    ///   connection from being made.
    static func checkSomethingListens(at path: String) throws(SessionSocketError) {
        Darwin.close(try SessionSocket.connect(to: path))
    }

    /// Writing to the descriptor once nobody reads at its other end fails with an
    /// error, and sends this process no SIGPIPE. macOS sets that on the descriptor.
    ///
    /// A socket of ours has it from the moment it was made (`makeStreamSocket`),
    /// and macOS refuses to set it again once the other end is closed: that is
    /// no failure.
    ///
    /// - Returns: Whether it is set.
    static func keepWritesFromRaisingSIGPIPE(_ descriptor: Int32) -> Bool {
        fcntl(descriptor, F_SETNOSIGPIPE, 1) >= 0 || raisesNoSIGPIPE(descriptor)
    }

    /// Whether a socket is set to send this process no SIGPIPE when it is written
    /// to with nobody reading at its other end.
    static func raisesNoSIGPIPE(_ descriptor: Int32) -> Bool {
        var value: Int32 = 0
        var size = socklen_t(MemoryLayout<Int32>.size)

        return getsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &value, &size) == 0 && value != 0
    }

    /// Gives the file at one path another name, unless something has that name
    /// already: a rename that replaces nothing. The first name is gone when it
    /// worked.
    ///
    /// - Returns: `nil` when it worked, and otherwise the system's `errno`, which is
    ///   `EEXIST` when the name is taken.
    static func name(_ temporary: String, asUnused path: String) -> Int32? {
        renamex_np(temporary, path, UInt32(RENAME_EXCL)) == 0 ? nil : errno
    }

    /// The system's call that gives the name, for a message about its failure.
    static let namingCall = "rename"
}

#endif
