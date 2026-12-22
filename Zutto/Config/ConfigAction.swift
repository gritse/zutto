//
//  ConfigAction.swift
//  Zutto
//

/// Everything that can happen to the settings the window works with.
nonisolated enum ConfigAction: Equatable, Sendable {
    /// The system switched between the light and the dark appearance, or the window
    /// just learned which one is in use. The settings are read for it.
    case appearanceChanged(isDark: Bool)

    /// The person asked to read the settings again, after changing the config file.
    case reloadRequested

    /// The person asked to edit the config file, which is opened in their editor.
    case openRequested

    /// The config could not be opened for editing. The message says why.
    case openFailed(message: String)

    /// The person has read why the config was not opened.
    case openFailureDismissed

    /// The settings for the current appearance were read.
    case loaded(Config)
}
