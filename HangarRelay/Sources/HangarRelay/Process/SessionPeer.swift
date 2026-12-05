//
//  SessionPeer.swift
//  Hangar
//

import Foundation

/// Who is at the other end of a connection over a session's socket, as the system
/// says it: no file beside the socket has to say which process a session is, and a
/// connection from another person's process is told from one's own.
nonisolated struct SessionPeer: Equatable, Sendable {
    /// The process that made the socket at the other end: for the window's end, the
    /// session's process.
    let pid: pid_t

    /// The user that process runs as.
    let uid: uid_t
}
