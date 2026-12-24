//
//  ConnectionsState.swift
//  ZuttoEngine
//

/// Where the engine is with each machine. So far that is with one login to it: nothing
/// keeps a connection.
nonisolated struct ConnectionsState: Equatable, Sendable {
    var logins: [Machine.ID: MachineLogin] = [:]

    /// How many logins were begun, which numbers the next one.
    var attempts = 0
}
