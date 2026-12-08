//
//  ConfigEffect.swift
//  Hangar
//

/// Side effects of reading the settings.
nonisolated enum ConfigEffect: Equatable, Sendable {
    /// Read the settings for the light or the dark appearance. The answer comes back
    /// as `loaded`.
    case load(isDark: Bool)

    /// Open the config file in the person's text editor, writing the default config
    /// first when there is none. Hangar reads what they change when they ask it to.
    case edit

    /// Restyle every running terminal.
    case apply(Config)
}
