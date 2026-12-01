//
//  ConfigEffect.swift
//  Hangar
//

/// Side effects of reading the settings.
nonisolated enum ConfigEffect: Equatable, Sendable {
    /// Read the settings for the light or the dark appearance. The answer comes back
    /// as `loaded`.
    case load(isDark: Bool)

    /// Restyle every running terminal.
    case apply(Config)
}
