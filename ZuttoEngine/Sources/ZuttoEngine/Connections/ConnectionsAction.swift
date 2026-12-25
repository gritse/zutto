//
//  ConnectionsAction.swift
//  ZuttoEngine
//

/// Everything that can happen to where the engine is with the machines' connections.
nonisolated enum ConnectionsAction: Equatable, Sendable {
    /// The person wants one machine tried again now.
    case tryAgain(Machine.ID)

    /// The person trusts the host key they were shown.
    case trust(HostKeyQuestion)

    /// A machine's connection did something: the one with this number, at this
    /// moment.
    case reported(Machine.ID, connection: Int, ConnectionReport, at: ContinuousClock.Instant)

    /// Every link the app let go of when it was left is closed.
    case linksClosed
}
