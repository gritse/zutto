//
//  SettingsHandler.swift
//  Zutto
//

import os

/// Carries out what changing the settings asks for: writing the config, and waiting for
/// the person to pause. Reports the outcome as actions.
final class SettingsHandler {
    /// How long after the last step of a slider or a stepper the config is written.
    static let usualPause = Duration.milliseconds(300)

    /// Receives the outcome, as the action that tells the window.
    var onAction: (SettingsAction) -> Void = { _ in }

    private let loader: any ConfigLoading
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Settings")

    /// The one thing that waits here.
    private enum Pending {
        case write
    }

    /// What waits for the person to pause. Without it there is no wait.
    private let pause: Debouncer<Pending>?

    /// - Parameters:
    ///   - loader: What changes the config file.
    ///   - pause: How long the wait is. With `nil` there is none, as tests want it.
    init(loader: any ConfigLoading, pause: Duration?) {
        self.loader = loader
        self.pause = pause.map { Debouncer(delay: $0) }
    }

    func execute(_ effect: SettingsEffect) {
        switch effect {
        case .write(let edits):
            write(edits)

        case .writeAfterPause:
            guard let pause else {
                onAction(.pauseEnded)

                return
            }

            pause.schedule(.write) { [weak self] in
                self?.onAction(.pauseEnded)
            }
        }
    }

    /// Whether nothing waits for the person to pause any more. Tests wait for it.
    var isIdle: Bool {
        pause?.isIdle ?? true
    }

    private func write(_ edits: [ConfigEdit]) {
        do throws(ConfigFileError) {
            try loader.edit(edits)
            onAction(.written)
        } catch {
            // The window may be gone by now, and then nobody is told.
            logger.error("Settings were not written: \(error.message, privacy: .public)")
            onAction(.writeFailed(message: error.message))
        }
    }
}
