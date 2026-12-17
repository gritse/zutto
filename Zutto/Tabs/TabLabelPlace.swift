//
//  TabLabelPlace.swift
//  Zutto
//

/// Where the shells of a workspace's tabs are, as far as what a tab is called goes,
/// without a name or a title: after the directory its shell is in, as this Mac's
/// system and another machine's agent tell it.
nonisolated enum TabLabelPlace: Equatable, Sendable {
    /// This Mac: the directory, with the home directory as `~`.
    case thisMac

    /// Another Mac, whose agent tells the directory (0.6).
    case catalogMac(RemoteMachine.ID)
}
