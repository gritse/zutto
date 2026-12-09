//
//  ImagePasteTarget.swift
//  Hangar
//

/// Where the images pasted into a tab would go, as the window knows the tab now.
nonisolated enum ImagePasteTarget: Equatable, Sendable {
    /// The tab is on this machine, which is reached, and shows its session.
    case machine(RemoteMachine)

    /// The tab is on the machine of this name, which is not reached, or the tab does
    /// not show its session now.
    case notReached(String)

    /// The tab is on this Mac, or gone: nothing is sent.
    case none
}
