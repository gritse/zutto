//
//  SessionDaemonAsking.swift
//  Hangar
//

import Darwin
import HangarRelay

/// Asks a daemon of Hangar Agent on this Mac who it is and how many sessions it holds:
/// the app asks no daemon to start a session (0.6). The live one connects to the
/// daemon's socket for each question (`SessionDaemonConnection`). A test hands in one
/// that answers what it is told to.
///
/// Whether there is a daemon to ask, and what is done when it does not answer, is
/// decided by whoever asks (`DaemonReadiness`, `DaemonCleanup`).
protocol SessionDaemonAsking: AnyObject {
    /// Asks the daemon who it is.
    func hello() async throws(DaemonAskError) -> DaemonHello

    /// Asks the daemon how many of the sessions it started still run. A daemon
    /// that does not know the question refuses it, with the status for usage.
    func sessions() async throws(DaemonAskError) -> Int
}
