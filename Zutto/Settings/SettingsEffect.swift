//
//  SettingsEffect.swift
//  Zutto
//

/// Side effects of changing the settings.
nonisolated enum SettingsEffect: Equatable, Sendable {
    /// Change the config file, at once and in one write. The answer comes back as
    /// `written` or `writeFailed`.
    case write([ConfigEdit])

    /// Say `pauseEnded` once this was not asked again for a moment.
    case writeAfterPause

    /// Do not say it: what waited is being written.
    case cancelPause
}
