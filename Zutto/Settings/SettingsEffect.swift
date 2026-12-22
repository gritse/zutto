//
//  SettingsEffect.swift
//  Zutto
//

/// Side effects of changing the settings.
nonisolated enum SettingsEffect: Equatable, Sendable {
    /// List the themes, fonts and sounds there are, and answer with `choicesListed`.
    case listChoices

    /// Play a sound the person just chose.
    case playSound(AttentionSound)

    /// Change the config file, at once and in one write. The answer comes back as
    /// `written` or `writeFailed`.
    case write([ConfigEdit])

    /// Say `pauseEnded` once this was not asked again for a moment.
    case writeAfterPause
}
