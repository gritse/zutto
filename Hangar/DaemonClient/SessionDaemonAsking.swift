//
//  SessionDaemonAsking.swift
//  Hangar
//

import Darwin
import HangarRelay

/// Asks Hangar's daemon on this Mac: who it is, to start a session, to start itself
/// again. The live one connects to the daemon's socket for each question
/// (`SessionDaemonConnection`). A test hands in one that answers what it is told to.
///
/// Whether there is a daemon to ask, and what is done when it does not answer, is
/// decided by whoever asks (`DaemonSessionStarter`).
protocol SessionDaemonAsking: AnyObject {
    /// Asks the daemon who it is.
    func hello() async throws(DaemonAskError) -> DaemonHello

    /// Has the daemon start a session that listens on a socket, and returns once it
    /// listens.
    ///
    /// - Parameter socket: The absolute path of the session's socket.
    /// - Returns: The session's process.
    func start(socket: String) async throws(DaemonAskError) -> pid_t

    /// Tells the daemon to exit, so that the system starts it again from the
    /// program that is in the app now. Its sessions run on.
    func restart() async throws(DaemonAskError)
}
