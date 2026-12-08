//
//  CatalogState.swift
//  Hangar
//

/// The part of the window's state that mirrors the catalogs of Hangar Agent: one for
/// each machine whose workspaces come from one. A machine that is not in it keeps its
/// workspaces in the window's layout, as before.
nonisolated struct CatalogState: Equatable, Sendable {
    var machines: [CatalogMachine: MachineCatalog] = [:]

    /// What the windows of this run of the app say they are, which an agent then
    /// says shows a session (`windows`).
    var hangar = ThisHangar.id
}
