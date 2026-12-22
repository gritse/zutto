//
//  ConfigEffect.swift
//  Zutto
//

/// Side effects of reading the settings.
nonisolated enum ConfigEffect: Equatable, Sendable {
    /// Read the settings for the light or the dark appearance. The answer comes back
    /// as `loaded`.
    case load(isDark: Bool)

    /// Open the config file in the person's text editor, writing the default config
    /// first when there is none. Zutto reads what they change when they ask it to.
    case open

    /// Restyle every running terminal.
    case apply(Config)
}
