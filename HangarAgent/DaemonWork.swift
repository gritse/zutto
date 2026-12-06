//
//  DaemonWork.swift
//  Hangar Agent
//

import HangarRelay

/// What the daemon does for whoever asks it: starts a session that listens on a
/// socket and says how that went, and says how many sessions it holds. The daemon's
/// own does it for real; a test hands in one that starts nothing.
nonisolated struct DaemonWork: Sendable {
    /// Starts a session that listens on a socket, and says how it went.
    let start: @Sendable (String) async -> SessionStarter.Outcome

    /// How many sessions it holds.
    let sessions: @Sendable () async -> Int
}
