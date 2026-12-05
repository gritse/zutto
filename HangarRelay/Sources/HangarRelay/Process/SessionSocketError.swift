//
//  SessionSocketError.swift
//  Hangar
//

import Foundation

/// What can go wrong with a session's socket, on either end of it.
public nonisolated enum SessionSocketError: Error, Equatable {
    /// The socket's path has this many bytes, more than an address holds
    /// (`SessionSocket.maxPathLength`).
    case pathTooLong(Int)

    /// No session listens there: the socket is missing (`ENOENT`), it is a file
    /// that a session which is gone left behind (`ECONNREFUSED`), or what is there
    /// is no socket (`ENOTSOCK`).
    case noSession(errno: Int32)

    /// Something listens there and takes no connection now: as many wait to be
    /// accepted as may, which a session that is stopped or stuck comes to. Linux
    /// says so. macOS refuses such a connection, which reads as `noSession`.
    case noAnswer

    /// A session listens on the path already.
    case inUse

    /// What listens there is another user's.
    case notOurs

    /// The folder the socket is to be in is not a folder of this user's.
    case folderNotOurs

    /// The folder the socket is to be in is this user's, and others can use it too.
    /// A session's folder has to be its user's alone, and a folder that is there is
    /// not changed to make it so.
    case folderOpenToOthers

    /// A system call failed, with its `errno`.
    case failed(call: String, errno: Int32)

    /// The failure in words, for a log and for whoever started the program. What a tab
    /// says to the person is worded on the side with the window.
    public var message: String {
        switch self {
        case .pathTooLong(let bytes):
            "the socket's path is \(bytes) bytes long, and at most \(SessionSocket.maxPathLength) fit"

        case .noSession(let code):
            "no session listens there (\(String(cString: strerror(code))))"

        case .noAnswer:
            "the session there does not answer: as many connections wait for it as may"

        case .inUse:
            "a session listens there already"

        case .notOurs:
            "what listens there is another user's"

        case .folderNotOurs:
            "the socket's folder is not a folder of this user's"

        case .folderOpenToOthers:
            "the socket's folder can be used by others: it has to be this user's alone (mode 700), and is left as it is"

        case .failed(let call, let code):
            "\(call) failed: \(String(cString: strerror(code)))"
        }
    }
}
