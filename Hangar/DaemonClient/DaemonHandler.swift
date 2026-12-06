//
//  DaemonHandler.swift
//  Hangar
//

/// Carries out what knowing where the daemon stands asks for, and reports what is
/// found out as actions.
final class DaemonHandler {
    /// Receives what was found out, as the action that tells the window.
    var onAction: (DaemonAction) -> Void = { _ in }

    private let watcher: any DaemonWatching

    /// - Parameter watcher: What looks where the agent stands, and says when that
    ///   changed.
    init(watcher: any DaemonWatching) {
        self.watcher = watcher

        watcher.onStanding = { [weak self] standing in
            self?.onAction(.standingChanged(standing))
        }
    }

    func execute(_ effect: DaemonEffect) {
        switch effect {
        case .check:
            watcher.check()

        case .openSettings:
            watcher.openSettings()
        }
    }
}
