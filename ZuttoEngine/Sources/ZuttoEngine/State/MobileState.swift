//
//  MobileState.swift
//  ZuttoEngine
//

/// Everything the engine knows, as values. A screen never reads it: what a screen
/// reads is in the store's objects, which `Showing` writes from it.
nonisolated struct MobileState: Equatable, Sendable {
    var machines = MachinesState()
    var connections = ConnectionsState()

    /// Whether the app was in front yet. Until then nothing is asked of a machine:
    /// a store that is made only reads what is kept.
    var isThere = false
}
