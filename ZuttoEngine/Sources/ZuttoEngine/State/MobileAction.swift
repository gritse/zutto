//
//  MobileAction.swift
//  ZuttoEngine
//

/// Everything that can change what the engine knows.
nonisolated enum MobileAction: Equatable, Sendable {
    /// The store was made: what is kept is read. Nothing is asked of a machine yet.
    case launched

    /// The app is in front. The first time, each machine is logged in to; each time,
    /// what the phone did not hand out before, as while it was locked, is read again.
    case becameActive

    case machines(MachinesAction)
    case connections(ConnectionsAction)
}
