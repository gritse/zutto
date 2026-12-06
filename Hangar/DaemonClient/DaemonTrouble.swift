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

    /// A daemon answers that is another build of Hangar, and could not be replaced
    /// by this one: another copy of the app has the agent.
    case otherCopy

    /// The agent is registered and the daemon does not answer, also after the
    /// system was asked to start it again.
    case noAnswer
}
