//
//  DaemonReducer.swift
//  Hangar
//

/// Applies what happened to the window's knowledge of whether the daemon that keeps
/// this Mac's catalog can be used, and returns what is to be done about it.
nonisolated func daemonReduce(standing: inout DaemonStanding, action: DaemonAction) -> [DaemonEffect] {
    switch action {
    case .standingChanged(let found):
        standing = found

        return []

    // The window's ending of everything takes these (`WorkspacesState+EndingEverything`).
    case .leftoversFound, .everythingEnded:
        return []
    }
}
