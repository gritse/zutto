//
//  DaemonTrouble.swift
//  Hangar
//

/// Why Hangar's daemon is not in use, and the app starts sessions itself.
nonisolated enum DaemonTrouble: Equatable, Sendable {
    /// The person has turned Hangar off under Login Items & Extensions, so the
    /// system does not run the daemon.
    case needsApproval

    /// The system would not register the agent, for this reason.
    case failed(reason: String)

    /// The daemon that answers is another build of this app's own program, as an
    /// update leaves it, and did not start again when it was asked to.
    case otherBuild

    /// The daemon that answers runs the program of another copy of the app, and
    /// registering this copy's agent in its place did not change that.
    case otherCopy

    /// The agent is registered and the daemon does not answer, also after the
    /// system was asked to start it again and the agent was registered anew.
    case noAnswer
}
