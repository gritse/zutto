//
//  ConnectionsAction.swift
//  ZuttoEngine
//

/// Everything that can happen to where the engine is with the machines.
nonisolated enum ConnectionsAction: Equatable, Sendable {
    /// The person wants one machine tried again now.
    case tryAgain(Machine.ID)

    /// The person trusts the host key they were shown.
    case trust(HostKeyQuestion)

    /// A login ended, the one with this number.
    case loginEnded(Machine.ID, attempt: Int, LoginEnd)
}
