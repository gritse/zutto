//
//  MobileState.swift
//  ZuttoEngine
//

/// Everything the engine knows, as values. A screen never reads it: what a screen
/// reads is in the store's objects, which `Showing` writes from it.
nonisolated struct MobileState: Equatable, Sendable {
    var machines = MachinesState()
    var connections = ConnectionsState()

    /// Whether the app is there. Until it was in front, and while it is left, nothing
    /// is asked of a machine.
    var presence = Presence.notYet
}
