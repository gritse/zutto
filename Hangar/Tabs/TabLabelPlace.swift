//
//  TabLabelPlace.swift
//  Hangar
//

/// Where the shells of a workspace's tabs are, as far as what a tab is called goes,
/// without a name or a title: after the directory its shell is in, as this Mac's
/// system and another Mac's agent tell it, or after its machine, where that is not
/// known.
nonisolated enum TabLabelPlace: Equatable, Sendable {
    /// This Mac: the directory, with the home directory as `~`.
    case thisMac

    /// Another Mac, whose agent tells the directory (0.6).
    case catalogMac(RemoteMachine.ID)

    /// A machine outside any catalog, where the directory is not known here (#18).
    case machine(RemoteMachine.ID)
}
