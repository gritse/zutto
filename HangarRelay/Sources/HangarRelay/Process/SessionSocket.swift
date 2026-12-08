//
//  SessionSocket.swift
//  Hangar
//

import Foundation

/// The Unix socket a session listens on, as both of its ends need it: its address,
/// connecting to it, who is at the other end of a connection, and how much a
/// connection holds on its way.
///
/// A socket is made with the system's calls and closed when a program is started. The
/// system has no way to make it so in one step, so whoever makes one does it where no
/// program is started in between: the app on the main actor, where it starts its own
/// shells, and a session in its server's actor, where its shell is started.
public nonisolated enum SessionSocket {
    /// How many bytes a socket's path may have: what an address holds, less the NUL
    /// that ends it. 103 on macOS and 107 on Linux. The folder the app keeps its
    /// sockets in is short for that reason (`SessionSockets`).
    public static let maxPathLength = MemoryLayout.size(ofValue: sockaddr_un().sun_path) - 1

    /// How many bytes a connection holds in each direction before a write has to
    /// wait: 256 KiB. The system gives a local socket 8 KiB, an eighth of a pipe's,
    /// which a paint of a few megabytes would cross in hundreds of small writes.
    static let bufferSize = 256 << 10

    /// The address of a socket at this path.
    ///
    /// - Throws: `.pathTooLong` when the path does not fit.
    static func address(for path: String) throws(SessionSocketError) -> sockaddr_un {
        let bytes = Array(path.utf8)

        guard bytes.count <= maxPathLength else {
            throw .pathTooLong(bytes.count)
        }

        var address = Platform.emptyAddress()

        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
        }

        return address
    }

    /// Hands an address to a system call the way those take one.
    static func withAddress<Result>(
        _ address: sockaddr_un,
        _ body: (UnsafePointer<sockaddr>, socklen_t) -> Result
    ) -> Result {
        withUnsafePointer(to: address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                body(address, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    /// A socket that is not connected or bound yet, and closed when a program is
    /// started.
    static func make() throws(SessionSocketError) -> Int32 {
        let descriptor = Platform.makeStreamSocket()

        guard descriptor >= 0 else {
            throw .failed(call: "socket", errno: errno)
        }

        guard DescriptorFlags.setCloseOnExec(descriptor) else {
            let code = errno

            close(descriptor)

            throw .failed(call: "fcntl", errno: code)
        }

        return descriptor
    }

    /// Connects to the session that listens at a path. It does not wait: a
    /// connection to a local socket is taken at once or refused, and where a system
    /// would have it wait, for a session that accepts nothing, it is asked not to
    /// (`Platform.connect`).
    ///
    /// In the app, call it on the main actor, where the app starts its own shells, so
    /// that none is started between the making of the socket and the setting of its
    /// flag.
    ///
    /// - Returns: The connection's descriptor, which is the caller's from here on.
    /// - Throws: `.noSession` when nothing listens there: nothing is at the path, a
    ///   session that is gone left its socket's file behind, or what is there is no
    ///   socket. `.noAnswer` when something listens and takes no connection now.
    public static func connect(to path: String) throws(SessionSocketError) -> Int32 {
        let address = try address(for: path)
        let descriptor = try make()

        let result = withAddress(address) { address, length in
            Platform.connect(descriptor, address, length)
        }

        guard result == 0 else {
            let code = errno

            close(descriptor)

            switch code {
            case ENOENT, ECONNREFUSED, ENOTSOCK:
                throw .noSession(errno: code)

            case EAGAIN:
                throw .noAnswer

            default:
                throw .failed(call: "connect", errno: code)
            }
        }

        setBufferSizes(of: descriptor)

        return descriptor
    }

    /// Who is at the other end of a connection, or `nil` when the system does not
    /// say, or the other end closed without a word.
    static func peer(of descriptor: Int32) -> SessionPeer? {
        Platform.peer(of: descriptor)
    }

    /// The folder a socket at this path is in: the path without its last part, as
    /// the system reads paths. Of a path without a folder it is empty.
    public static func folder(of path: String) -> String {
        var parts = path.split(separator: "/", omittingEmptySubsequences: true)

        guard !parts.isEmpty else {
            return path.hasPrefix("/") ? "/" : ""
        }

        parts.removeLast()

        let folder = parts.joined(separator: "/")

        return path.hasPrefix("/") ? "/" + folder : folder
    }

    /// Gives a connection room for `bufferSize` bytes in each direction. Both ends
    /// do it, each for what it sends and what it receives.
    ///
    /// - Returns: Whether both were set. A connection works without, in smaller steps.
    @discardableResult
    static func setBufferSizes(of descriptor: Int32) -> Bool {
        var size = Int32(bufferSize)
        let length = socklen_t(MemoryLayout<Int32>.size)

        let sending = setsockopt(descriptor, SOL_SOCKET, SO_SNDBUF, &size, length) == 0
        let receiving = setsockopt(descriptor, SOL_SOCKET, SO_RCVBUF, &size, length) == 0

        return sending && receiving
    }
}
