//
//  DaemonHandler.swift
//  Hangar
//

/// Carries out what knowing where the daemon stands asks for, and reports what is
/// found out as actions. It also has the copies of the agent that are of no use
/// taken away, which reports nothing.
final class DaemonHandler {
    /// Receives what was found out, as the action that tells the window.
    var onAction: (DaemonAction) -> Void = { _ in }

    private let watcher: any DaemonWatching

    private let cleanup: any DaemonCleaning

    /// - Parameters:
    ///   - watcher: What looks where the agent stands, and says when that changed.
    ///   - cleanup: What takes away the copies of the agent that are of no use.
    init(watcher: any DaemonWatching, cleanup: any DaemonCleaning) {
        self.watcher = watcher
        self.cleanup = cleanup

        watcher.onStanding = { [weak self] standing in
            self?.onAction(.standingChanged(standing))
        }
    }

    func execute(_ effect: DaemonEffect) {
        switch effect {
        case .check:
            watcher.check()

        case .prepare:
            watcher.prepare()

        case .cleanUp(let keepsLoginJob):
            cleanup.start(keepsLoginJob: keepsLoginJob)

        case .findLeftovers(let sockets):
            onAction(.leftoversFound(cleanup.leftovers(besides: sockets)))

        case .endEverything(let leftovers):
            Task { [cleanup] in
                let left = await cleanup.endEverything(leftovers: leftovers)

                self.onAction(.everythingEnded(left: left))
            }
        }
    }
}
