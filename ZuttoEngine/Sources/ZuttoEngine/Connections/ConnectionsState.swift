//
//  ConnectionsState.swift
//  ZuttoEngine
//

/// Where the engine is with the connection to each machine: one record a machine, the
/// typed fact of what its connection did last. Whether and when anything is tried
/// again is no part of it.
nonisolated struct ConnectionsState: Equatable, Sendable {
    var records: [Machine.ID: ConnectionRecord] = [:]

    /// How many connections were numbered, which numbers the next one.
    var numbered = 0
}
