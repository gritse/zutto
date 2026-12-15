//
//  UpdatesHandler.swift
//  Zutto
//

/// Carries out what the window asks of the updater, and reports what the updater
/// says as actions.
final class UpdatesHandler {
    /// Receives what the updater said, as the action that tells the window.
    var onAction: (UpdatesAction) -> Void = { _ in }

    private let updater: any AppUpdating

    /// - Parameter updater: What looks for a new version and installs it.
    init(updater: any AppUpdating) {
        self.updater = updater

        updater.onCanCheck = { [weak self] canCheck in
            self?.onAction(.canCheckChanged(canCheck))
        }
    }

    func execute(_ effect: UpdatesEffect) {
        switch effect {
        case .apply(let settings):
            updater.apply(settings)

        case .check:
            updater.checkForUpdates()
        }
    }
}
