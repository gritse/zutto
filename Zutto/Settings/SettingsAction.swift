//
//  SettingsAction.swift
//  Zutto
//

/// Everything that can happen to the settings window and what is changed in it.
nonisolated enum SettingsAction: Equatable, Sendable {
    /// The person chose "Settings…".
    case openRequested

    /// The person chose to close what is in front while that is the settings window.
    case closeRequested

    /// The settings window was opened or closed as requested.
    case windowRequestDone

    /// The settings window became the key window, or stopped being it.
    case windowKeyChanged(isKey: Bool)

    /// The settings window went away.
    case windowClosed

    /// The person went to another tab of it.
    case paneLeft

    /// What there is to choose from was listed.
    case choicesListed(SettingsChoices)

    /// The person chose a sound, and hears it once it is written.
    case soundChosen([ConfigEdit], heard: AttentionSound?)

    /// The person changed something in one step: ticked a box, chose from a menu, ended
    /// typing a number, or took a setting out of the config. All of it is one write; none is no change.
    case changed([ConfigEdit])

    /// The person is changing something that goes on for a while, as dragging a slider.
    /// It is written once they pause.
    case adjusted([ConfigEdit])

    /// The person recorded keys for a command, or cleared them with `nil`.
    case keysRecorded(KeyStroke?, for: AppCommand)

    /// The command takes the keys from what has them.
    case takeoverAccepted(KeyTakeover)

    /// It does not.
    case takeoverDeclined

    /// They paused.
    case pauseEnded

    /// The config was changed.
    case written

    /// The config could not be changed. The message says why.
    case writeFailed(message: String)

    /// The person has read why.
    case failureDismissed
}
