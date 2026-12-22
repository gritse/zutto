//
//  SettingsEffect.swift
//  Zutto
//

/// Side effects of changing the settings.
nonisolated enum SettingsEffect: Equatable, Sendable {
    /// List the themes, fonts and sounds there are, and answer with `choicesListed`.
    case listChoices

    /// Change the config file, at once and in one write. The answer comes back as
    /// `written` or `writeFailed`. A sound that was chosen is played once it is written.
    case write([ConfigEdit], heard: AttentionSound? = nil)

    /// Put the panel of colours away: no well is on screen that it would change.
    case closeColorPanel

    /// Say `pauseEnded` once this was not asked again for a moment.
    case writeAfterPause
}
