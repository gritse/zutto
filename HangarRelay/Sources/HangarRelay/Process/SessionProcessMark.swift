//
//  SessionProcessMark.swift
//  Hangar
//

import Foundation

/// Which process a session is, noted while a connection to it is open, so that the
/// session can be told to end later without its socket: by then the socket's file may
/// be gone, and a session that has a window does not look for it.
///
/// A process id alone is not enough for that. Once the session has ended, its number
/// is free for another program, and a signal would go there. So the mark keeps when
/// the process started beside its number: no other process has both.
public nonisolated struct SessionProcessMark: Equatable, Sendable {
    public let pid: pid_t

    /// When the process started, as the system has it.
    private let startMoment: UInt64

    /// The mark of the process of this id as it runs now, or `nil` when there is
    /// none, or it is not this user's to ask about.
    init?(pid: pid_t) {
        guard pid > 1, let birth = Platform.birth(of: pid) else {
            return nil
        }

        self.pid = pid

        startMoment = birth.moment
    }

    /// Whether the process that was marked still runs: one of this number, started
    /// at that time, by this user.
    var isStillThere: Bool {
        guard let birth = Platform.birth(of: pid) else {
            return false
        }

        return birth.moment == startMoment && birth.uid == getuid()
    }
}
