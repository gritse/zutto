//
//  SessionProcessMark.swift
//  Hangar
//

import Darwin

/// Which process a session is, noted while a connection to it is open, so that the
/// session can be told to end later without its socket: by then the socket's file may
/// be gone, and a session that has a window does not look for it.
///
/// A process id alone is not enough for that. Once the session has ended, its number
/// is free for another program, and a signal would go there. So the mark keeps when
/// the process started beside its number: no other process has both.
nonisolated struct SessionProcessMark: Equatable, Sendable {
    let pid: pid_t

    /// When the process started, as the system has it.
    private let startSeconds: UInt64
    private let startMicroseconds: UInt64

    /// The mark of the process of this id as it runs now, or `nil` when there is
    /// none, or it is not this user's to ask about.
    init?(pid: pid_t) {
        guard pid > 1, let info = Self.info(of: pid) else {
            return nil
        }

        self.pid = pid

        startSeconds = info.pbi_start_tvsec
        startMicroseconds = info.pbi_start_tvusec
    }

    /// Whether the process that was marked still runs: one of this number, started
    /// at that time, by this user.
    var isStillThere: Bool {
        guard let info = Self.info(of: pid) else {
            return false
        }

        return info.pbi_start_tvsec == startSeconds && info.pbi_start_tvusec == startMicroseconds && info.pbi_uid == getuid()
    }

    private static func info(of pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }

        return info
    }
}
