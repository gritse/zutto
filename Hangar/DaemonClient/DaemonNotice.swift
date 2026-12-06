//
//  DaemonNotice.swift
//  Hangar
//

/// What the window tells the person while Hangar's daemon is not in use, and the app
/// starts the sessions on this Mac itself: why, which decides what they can do about
/// it.
nonisolated struct DaemonNotice: Equatable, Sendable {
    let trouble: DaemonTrouble

    /// Whether turning Hangar on under Login Items & Extensions is what helps: the
    /// person turned its background activity off there.
    var isAboutApproval: Bool {
        trouble == .needsApproval
    }
}
