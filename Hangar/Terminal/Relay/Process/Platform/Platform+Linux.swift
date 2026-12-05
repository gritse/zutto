//
//  Platform+Linux.swift
//  Hangar
//

#if os(Linux)

import Foundation

// What `Platform` answers on Linux about descriptors and sockets. What it answers about
// a process and about where things are is in `Platform+LinuxSystem.swift`, and how a
// session's process is started in `Platform+LinuxSpawning.swift`.
//
// The C library comes with Foundation, whichever it is: musl in the static build that
// ships, which is the one this is built and tested with.

// The system's calls whose names `Platform` has taken, under names of their own: in
// the extension below the plain name means `Platform`'s.

nonisolated private func systemRead(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
    read(descriptor, buffer, count)
}

nonisolated private func systemWrite(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int {
    write(descriptor, buffer, count)
}

@discardableResult
nonisolated private func systemClose(_ descriptor: Int32) -> Int32 {
    close(descriptor)
}

nonisolated private func systemConnect(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
    connect(descriptor, address, length)
}

nonisolated private func systemBind(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
    bind(descriptor, address, length)
}

nonisolated private func systemListen(_ descriptor: Int32, _ backlog: Int32) -> Int32 {
    listen(descriptor, backlog)
}

nonisolated extension Platform {
    // MARK: Calls whose names a type here has taken

    static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
        systemRead(descriptor, buffer, count)
    }

    static func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int {
        systemWrite(descriptor, buffer, count)
    }

    @discardableResult
    static func close(_ descriptor: Int32) -> Int32 {
        systemClose(descriptor)
    }

    /// The next connection that waits on a listening socket, or -1. It is closed
    /// when a program is started from the moment it is there.
    static func accept(_ listening: Int32) -> Int32 {
        accept4(listening, nil, nil, closedOnExec)
    }

    static func connect(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        systemConnect(descriptor, address, length)
    }

    static func bind(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        systemBind(descriptor, address, length)
    }

    static func listen(_ descriptor: Int32, _ backlog: Int32) -> Int32 {
        systemListen(descriptor, backlog)
    }

    // MARK: A socket

    // glibc declares these as an enum's cases, where musl has plain numbers.
    #if canImport(Glibc)
    private static let stream = Int32(SOCK_STREAM.rawValue)
    private static let datagram = Int32(SOCK_DGRAM.rawValue)
    private static let closedOnExec = Int32(SOCK_CLOEXEC.rawValue)
    #else
    private static let stream = SOCK_STREAM
    private static let datagram = SOCK_DGRAM
    private static let closedOnExec = SOCK_CLOEXEC
    #endif

    /// A local stream socket, or -1, closed when a program is started.
    static func makeStreamSocket() -> Int32 {
        socket(AF_UNIX, stream | closedOnExec, 0)
    }

    /// A local socket's address without its path.
    static func emptyAddress() -> sockaddr_un {
        var address = sockaddr_un()

        address.sun_family = sa_family_t(AF_UNIX)

        return address
    }

    /// Who is at the other end of a connection, or `nil` when the system does not
    /// say, or the other end closed and left nothing to read.
    ///
    /// Linux names the peer of a connection for as long as the descriptor is open,
    /// also once the other end is closed, and hands out a connection that was
    /// closed before it was accepted. macOS does neither. So the connection is
    /// looked at as well, without taking anything from it: at its end with nothing
    /// before it, nobody is there, which is what macOS says of such a connection.
    static func peer(of descriptor: Int32) -> SessionPeer? {
        var credentials = ucred()
        var size = socklen_t(MemoryLayout<ucred>.size)

        guard getsockopt(descriptor, SOL_SOCKET, SO_PEERCRED, &credentials, &size) == 0 else {
            return nil
        }

        var byte: UInt8 = 0

        guard recv(descriptor, &byte, 1, Int32(MSG_PEEK) | Int32(MSG_DONTWAIT)) != 0 else {
            return nil
        }

        return SessionPeer(pid: credentials.pid, uid: credentials.uid)
    }

    /// Asks whether something listens on the socket at a path, without connecting
    /// to it: a socket of another kind, for single messages, is pointed at the path.
    /// The system refuses that with "wrong kind of socket" when a socket is alive
    /// behind the file, and with "refused" when the file is all that is left of one.
    /// No connection is made, so the session that listens has nothing to accept.
    ///
    /// A connection that is made and closed at once, which is how macOS is asked,
    /// is no safe question on Linux: the session can accept it before it is closed,
    /// and then serves it as a window, which takes the session from the window it
    /// has, or ends a session that has no shell yet. Seen in the tests: `start` on a
    /// socket in use ended the session that listened there, three runs of four.
    ///
    /// - Throws: `.noSession` when nothing listens there, and whatever else kept the
    ///   question from being asked.
    static func checkSomethingListens(at path: String) throws(SessionSocketError) {
        let address = try SessionSocket.address(for: path)
        let descriptor = socket(AF_UNIX, datagram | closedOnExec, 0)

        guard descriptor >= 0 else {
            throw .failed(call: "socket", errno: errno)
        }

        let result = SessionSocket.withAddress(address) { address, length in
            systemConnect(descriptor, address, length)
        }

        let code = errno

        systemClose(descriptor)

        // Connected: a socket for single messages is there, which is nobody's
        // session, and somebody's all the same.
        guard result != 0 else {
            return
        }

        switch code {
        case EPROTOTYPE:
            return

        case ENOENT, ECONNREFUSED, ENOTSOCK:
            throw .noSession(errno: code)

        default:
            throw .failed(call: "connect", errno: code)
        }
    }

    /// Writing to a descriptor once nobody reads at its other end fails with an
    /// error, and sends this process no SIGPIPE. Linux has no such setting for a
    /// descriptor that is written with `write(2)`, so the signal is ignored by the
    /// whole process from here on. A shell does not inherit that: SwiftTerm resets
    /// every signal before it starts one (`Pty.swift` 113–131 at `6d86d9f`).
    ///
    /// - Returns: Whether it was set, which it always is.
    static func keepWritesFromRaisingSIGPIPE(_ descriptor: Int32) -> Bool {
        signal(SIGPIPE, SIG_IGN)

        return true
    }

    /// Gives the file at one path another name, unless something has that name
    /// already: a second name for the same file, which the system refuses when the
    /// name is taken, and then the first name is removed. Linux can also rename
    /// without replacing (`renameat2`), which the static build's C library does not
    /// have.
    ///
    /// - Returns: `nil` when it worked, and otherwise the system's `errno`, which is
    ///   `EEXIST` when the name is taken.
    static func name(_ temporary: String, asUnused path: String) -> Int32? {
        guard link(temporary, path) == 0 else {
            return errno
        }

        unlink(temporary)

        return nil
    }

    /// The system's call that gives the name, for a message about its failure.
    static let namingCall = "link"
}

#endif
