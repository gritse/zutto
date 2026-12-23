//
//  SettingsHandler.swift
//  Zutto
//

import AppKit
import os

/// Carries out what changing the settings asks for: writing the config, waiting for the
/// person to pause, listing what there is to choose from, and playing a sound that was
/// chosen. Reports the outcome as actions.
final class SettingsHandler {
    /// How long after the last step of a slider or a stepper the config is written.
    static let usualPause = Duration.milliseconds(300)

    /// Receives the outcome, as the action that tells the window.
    var onAction: (SettingsAction) -> Void = { _ in }

    private let loader: any ConfigLoading
    private let sounds: any SoundPlaying
    private let system: SystemChoices
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Settings")

    /// The one thing that waits here.
    private enum Pending {
        case write
    }

    /// What waits for the person to pause. Without it there is no wait.
    private let pause: Debouncer<Pending>?

    /// - Parameters:
    ///   - loader: What changes the config file, and knows the themes.
    ///   - sounds: What plays a sound that was chosen.
    ///   - system: The fonts and sounds the Mac has.
    ///   - pause: How long the wait is. With `nil` there is none, as tests want it.
    init(loader: any ConfigLoading, sounds: any SoundPlaying, system: SystemChoices, pause: Duration?) {
        self.loader = loader
        self.sounds = sounds
        self.system = system
        self.pause = pause.map { Debouncer(delay: $0) }
    }

    func execute(_ effect: SettingsEffect) {
        switch effect {
        case .listChoices:
            onAction(.choicesListed(SettingsChoices(themes: loader.themeNames(), fonts: system.fontFamilies(), sounds: system.soundNames())))

        case .write(let edits, let sound):
            write(edits, heard: sound)

        case .closeColorPanel:
            if NSColorPanel.sharedColorPanelExists {
                NSColorPanel.shared.close()
            }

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

    private func write(_ edits: [ConfigEdit], heard sound: AttentionSound?) {
        do throws(ConfigFileError) {
            try loader.edit(edits)
        } catch {
            // The window may be gone by now, and then nobody is told.
            logger.error("Settings were not written: \(error.message, privacy: .public)")
            onAction(.writeFailed(message: error.message))

            return
        }

        onAction(.written)

        if let sound {
            play(sound)
        }
    }

    private func play(_ sound: AttentionSound) {
        do {
            try sounds.play(sound)
        } catch {
            logger.error("\(error.message, privacy: .public)")
        }
    }
}
