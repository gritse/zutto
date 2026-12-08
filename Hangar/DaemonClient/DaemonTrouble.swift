//
//  DaemonTrouble.swift
//  Hangar
//

/// Why Hangar Agent's daemon cannot be used, and this Mac's catalog is not reached.
nonisolated enum DaemonTrouble: Equatable, Sendable {
    /// The agent could not be copied out or its launch agent started, for this
    /// reason, or its build cannot be read.
    case failed(reason: String)

    /// What answers on the daemon's socket is not the daemon of the agent in this
    /// app.
    case otherBuild

    /// The launch agent is loaded and the daemon does not answer, also after the
    /// system was asked to start it again and the agent was installed anew.
    case noAnswer
}
