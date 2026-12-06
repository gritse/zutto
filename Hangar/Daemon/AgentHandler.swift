//
//  AgentHandler.swift
//  Hangar
//

/// Carries out what knowing where the daemon stands asks for, and reports what is
/// found out as actions.
final class AgentHandler {
    /// Receives what was found out, as the action that tells the window.
    var onAction: (AgentAction) -> Void = { _ in }

    private let watcher: any AgentWatching

    /// - Parameter watcher: What looks where the agent stands, and says when that
    ///   changed.
    init(watcher: any AgentWatching) {
        self.watcher = watcher

        watcher.onStanding = { [weak self] standing in
            self?.onAction(.standingChanged(standing))
        }
    }

    func execute(_ effect: AgentEffect) {
        switch effect {
        case .check:
            watcher.check()

        case .openSettings:
            watcher.openSettings()
        }
    }
}
