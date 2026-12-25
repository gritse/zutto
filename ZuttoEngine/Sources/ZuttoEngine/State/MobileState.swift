//
//  MobileState.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Everything the engine knows, as values. A screen never reads it: what a screen
/// reads is in the store's objects, which `Showing` writes from it.
nonisolated struct MobileState: Equatable, Sendable {
    var machines = MachinesState()
    var connections = ConnectionsState()

    /// What the machines' agents told, and where the engine is with each: the shared
    /// library's part, which only its reducer changes (`catalogReduce`), but for a
    /// machine that comes or goes, as on the Mac. A machine is named in it by its id.
    ///
    /// `nil` until the keychain said what this run of the app is called to the
    /// sessions (`MachineChanges.zutto`), which the part is made with. No agent is
    /// followed before.
    var catalog: CatalogState?

    /// Whether the app is there. Until it was in front, and while it is left, nothing
    /// is asked of a machine.
    var presence = Presence.notYet
}
