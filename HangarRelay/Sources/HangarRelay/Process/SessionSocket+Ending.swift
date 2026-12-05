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

nonisolated extension SessionSocket {
    /// Which process the session at the other end of an open connection is, to end
    /// it later without its socket (`endSession(_:)`). `nil` when the system does
    /// not say, or the process is another user's.
    public static func mark(ofTheSessionOn descriptor: Int32) -> SessionProcessMark? {
        guard let peer = peer(of: descriptor), peer.uid == getuid() else {
            return nil
        }

        return SessionProcessMark(pid: peer.pid)
    }

    /// Tells the session that was marked to end, if its process is still there.
    ///
    /// - Returns: Whether it was told.
    @discardableResult
    public static func endSession(_ mark: SessionProcessMark) -> Bool {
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
    public static func endSession(at path: String) -> pid_t? {
        try? tellSessionToEnd(at: path)
    }

    /// Tells the session that listens at a path to end, and says why it could not
    /// when it could not. What is at the path is left as it is.
    ///
    /// The session takes the connection for a window, and with it the place of a
    /// window it had: that one is told so. It hears nothing more, and ends.
    ///
    /// - Returns: The process that was told.
    /// - Throws: `.noSession` when nothing listens there, `.noAnswer` when a session
    ///   is there and takes no connection, `.notOurs` when what listens is another
    ///   user's, and `.failed` when the system refused the connection or the signal.
    static func tellSessionToEnd(at path: String) throws(SessionSocketError) -> pid_t {
        let descriptor = try connect(to: path)

        defer {
            close(descriptor)
        }

        // The other end went between the connecting and the asking: it is gone.
        guard let peer = peer(of: descriptor) else {
            throw .noSession(errno: ECONNREFUSED)
        }

        guard peer.uid == getuid() else {
            throw .notOurs
        }

        guard kill(peer.pid, SIGTERM) == 0 else {
            let code = errno

            // A process that is gone by now was the session, and has ended.
            throw code == ESRCH ? .noSession(errno: ECONNREFUSED) : .failed(call: "kill", errno: code)
        }

        return peer.pid
    }
}
