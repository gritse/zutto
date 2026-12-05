//
//  Platform+LinuxSocket.swift
//  Hangar
//

#if os(Linux)

import Foundation

// What `Platform` answers on Linux about the two ends of a session's socket: who is at
// the other end of a connection, and whether something listens at a path.

nonisolated extension Platform {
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

        guard recv(descriptor, &byte, 1, MSG_PEEK | MSG_DONTWAIT) != 0 else {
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
        let descriptor = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0)

        guard descriptor >= 0 else {
            throw .failed(call: "socket", errno: errno)
        }

        let result = SessionSocket.withAddress(address) { address, length in
            connect(descriptor, address, length)
        }

        let code = errno

        close(descriptor)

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
}

#endif
