//
//  CatalogState.swift
//  Zutto
//

/// The part of the window's state that mirrors the catalogs of Zutto Agent: one for
/// each machine whose workspaces come from one. A machine that is not in it keeps its
/// workspaces in the window's layout, as before.
public nonisolated struct CatalogState: Equatable, Sendable {
    public var machines: [CatalogMachine: MachineCatalog]

    /// What the windows of the app say they are in their `hello` (`WireHello.zutto`),
    /// which an agent then says shows a session (`windows`): whoever makes the state
    /// says it, and a session shown under another id is shown elsewhere.
    let zutto: String

    public init(machines: [CatalogMachine: MachineCatalog] = [:], zutto: String) {
        self.machines = machines
        self.zutto = zutto
    }
}
