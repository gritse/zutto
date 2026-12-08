//
//  CatalogMachine.swift
//  Hangar
//

/// Which Mac a catalog is of: the one whose Hangar Agent keeps the workspaces and
/// sessions the window mirrors. This Mac, or a Mac the person listed in
/// `remotes.json` with `"kind": "mac"`, known by its name there.
///
/// Two Macs may have catalogs with the same ids, as clones of one disk do: every
/// lookup of a catalog's workspace or session is made within its machine.
nonisolated enum CatalogMachine: Hashable, Sendable {
    /// This Mac's agent, reached on its socket.
    case thisMac

    /// The agent of the Mac of this name in the list, reached through `ssh`.
    case mac(RemoteMachine.ID)

    /// The machine a workspace of it has as its machine: `nil` for this Mac.
    var remoteName: RemoteMachine.ID? {
        switch self {
        case .thisMac: nil
        case .mac(let name): name
        }
    }
}
