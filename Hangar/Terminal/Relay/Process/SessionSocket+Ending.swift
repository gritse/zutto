//
//  SessionSocket+Ending.swift
//  Hangar
//

import Foundation

// Ending a session without speaking to it: its process is told to end, with SIGTERM,
// which every version of a session takes to mean "end, shell included"
// (`SessionProcess+Ending.swift`). This is for a session nobody can tell otherwise: one
// that does not speak this app's protocol, and one that the app leaves for good.
//
// Which process a session is, is asked of its socket: the system names the process at
// the other end of a connection. No file says it.

extension SessionSocket {
    /// Which process the session at the other end of an open connection is, to end
    /// it later without its socket (`endSession(_:)`). `nil` when the system does
    /// not say, or the process is another user's.
    static func mark(ofTheSessionOn descriptor: Int32) -> SessionProcessMark? {
        guard let peer = peer(of: descriptor), peer.uid == getuid() else {
            return nil
        }

        return SessionProcessMark(pid: peer.pid)
    }

    /// Tells the session that was marked to end, if its process is still there.
    ///
    /// - Returns: Whether it was told.
    @discardableResult
    static func endSession(_ mark: SessionProcessMark) -> Bool {
        guard mark.isStillThere else {
            return false
        }

        return kill(mark.pid, SIGTERM) == 0
    }

    /// Tells the session that listens at a path to end. Connecting shows that a
    /// session listens there now, and which process it is. Nothing happens when
    /// nothing listens there, and what is at the path is left as it is.
    ///
    /// - Returns: The process that was told, or `nil` when none was.
    @discardableResult
    static func endSession(at path: String) -> pid_t? {
        guard let descriptor = try? connect(to: path) else {
            return nil
        }

        defer {
            close(descriptor)
        }

        guard let mark = mark(ofTheSessionOn: descriptor), kill(mark.pid, SIGTERM) == 0 else {
            return nil
        }

        return mark.pid
    }
}
