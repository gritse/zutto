//
//  CatalogMachine.swift
//  Hangar
//

/// Which Mac a catalog is of: the one whose Hangar Agent keeps the workspaces and
/// sessions the window mirrors. Today only this Mac; a Mac the person listed comes
/// with remote Macs (0.6, step 9).
nonisolated enum CatalogMachine: Hashable, Sendable {
    /// This Mac's agent, reached on its socket.
    case thisMac
}
