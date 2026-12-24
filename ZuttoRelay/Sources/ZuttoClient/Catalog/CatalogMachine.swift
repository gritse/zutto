//
//  CatalogMachine.swift
//  Zutto
//

/// Which machine a catalog is of: the one whose agent keeps the workspaces and
/// sessions the window mirrors. This Mac, or a machine the person listed in
/// `remotes.json`, a Mac or a Linux machine, known by its name there.
///
/// Two machines may have catalogs with the same ids, as clones of one disk do: every
/// lookup of a catalog's workspace or session is made within its machine.
public nonisolated enum CatalogMachine: Hashable, Sendable {
    /// This Mac's agent, reached on its socket.
    case thisMac

    /// The agent of the machine of this name in the list, reached through `ssh`.
    case machine(String)

    /// The machine a workspace of it has as its machine: `nil` for this Mac.
    public var remoteName: String? {
        switch self {
        case .thisMac: nil
        case .machine(let name): name
        }
    }
}
