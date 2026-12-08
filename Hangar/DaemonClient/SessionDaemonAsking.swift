//
//  SessionDaemonAsking.swift
//  Hangar
//

import Darwin
import HangarRelay

/// Asks a daemon of Hangar Agent on this Mac: who it is, to start a session, how many
/// sessions it holds. The live one connects to the daemon's socket for each question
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

    /// Asks the daemon how many of the sessions it started still run. A daemon
    /// that does not know the question refuses it, with the status for usage.
    func sessions() async throws(DaemonAskError) -> Int

    /// Asks the agent that keeps the catalog, on the agent's socket beside the
    /// daemon's (`AgentSocket`), who it is: any copy's daemon may hold it. One
    /// whose versions have none in common with the app's is refused.
    func agentHello() async throws(DaemonAskError) -> DaemonHello
}
