//
//  DaemonReducer.swift
//  Hangar
//

/// Applies what happened to the window's knowledge of who starts the sessions on this
/// Mac, and returns what is to be done about it.
nonisolated func daemonReduce(standing: inout DaemonStanding, action: DaemonAction) -> [DaemonEffect] {
    switch action {
    case .standingChanged(let found):
        standing = found

        return []

    case .settingsRequested:
        return [.openSettings]
    }
}
