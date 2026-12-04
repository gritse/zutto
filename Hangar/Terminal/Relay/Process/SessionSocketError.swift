//
//  SessionSocketError.swift
//  Hangar
//

import Darwin

/// What can go wrong with a session's socket, on either end of it.
nonisolated enum SessionSocketError: Error, Equatable {
    /// The socket's path has this many bytes, more than an address holds
    /// (`SessionSocket.maxPathLength`).
    case pathTooLong(Int)

    /// No session listens there: the socket is missing (`ENOENT`), or it is a file
    /// that a session which is gone left behind (`ECONNREFUSED`).
    case noSession(errno: Int32)

    /// A session listens on the path already.
    case inUse

    /// The folder the socket is to be in is not a folder of this user's.
    case folderNotOurs

    /// A system call failed, with its `errno`.
    case failed(call: String, errno: Int32)

    /// The failure in words, for a log and for whoever started the program. What a tab
    /// says to the person is worded on the side with the window.
    var message: String {
        switch self {
        case .pathTooLong(let bytes):
            "the socket's path is \(bytes) bytes long, and at most \(SessionSocket.maxPathLength) fit"

        case .noSession(let code):
            "no session listens there (\(String(cString: strerror(code))))"

        case .inUse:
            "a session listens there already"

        case .folderNotOurs:
            "the socket's folder is not a folder of this user's"

        case .failed(let call, let code):
            "\(call) failed: \(String(cString: strerror(code)))"
        }
    }
}
