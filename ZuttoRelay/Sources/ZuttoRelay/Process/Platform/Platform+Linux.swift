//
//  Platform+Linux.swift
//  Zutto
//

#if os(Linux)

import Foundation

// What `Platform` answers on Linux about descriptors and sockets. Who is at the other
// end of a connection, and whether something listens at a path, are in
// `Platform+LinuxSocket.swift`, what it answers about a process and about where things
// are in `Platform+LinuxSystem.swift`, and how a session's process is started in
// `Platform+LinuxSpawning.swift`.
//
// The C library comes with Foundation, and is musl: the static build is the one that
// ships and the one this is built and tested with. glibc declares a few of the
// constants used here in another way, the kinds of a socket for one, and would need
// them read differently.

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

    public static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
        systemRead(descriptor, buffer, count)
    }

    public static func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int {
        systemWrite(descriptor, buffer, count)
    }

    @discardableResult
    public static func close(_ descriptor: Int32) -> Int32 {
        systemClose(descriptor)
    }

    /// Makes a pipe whose ends no program that is started gets, and says whether it could:
    /// `ends` has the one to read from first. They are so from the first moment (`pipe2`), as
    /// another thread may start a program at any: it would hold the end that is written to,
    /// and whoever reads the pipe would wait for that program's end.
    public static func pipe(_ ends: inout [Int32]) -> Bool {
        pipe2(&ends, O_CLOEXEC) == 0
    }

    /// The next connection that waits on a listening socket, or -1. It is closed
    /// when a program is started from the moment it is there.
    static func accept(_ listening: Int32) -> Int32 {
        accept4(listening, nil, nil, SOCK_CLOEXEC)
    }

    /// Connects a socket, without waiting. Linux has a connection to a local socket
    /// wait when as many wait to be accepted as may, which a session that is
    /// stopped or stuck comes to: seen with one stopped by SIGSTOP, where the tenth
    /// connection waited. So the socket is set not to block for the call, which
    /// then fails at once with `EAGAIN`, and is as it was afterwards.
    static func connect(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        let flags = fcntl(descriptor, F_GETFL)

        guard flags >= 0, fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) == 0 else {
            return systemConnect(descriptor, address, length)
        }

        let result = systemConnect(descriptor, address, length)
        let code = errno

        _ = fcntl(descriptor, F_SETFL, flags)
        errno = code

        return result
    }

    static func bind(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        systemBind(descriptor, address, length)
    }

    static func listen(_ descriptor: Int32, _ backlog: Int32) -> Int32 {
        systemListen(descriptor, backlog)
    }

    // MARK: A socket

    /// A local stream socket, or -1, closed when a program is started.
    static func makeStreamSocket() -> Int32 {
        socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0)
    }

    /// A local socket's address without its path.
    static func emptyAddress() -> sockaddr_un {
        var address = sockaddr_un()

        address.sun_family = sa_family_t(AF_UNIX)

        return address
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
