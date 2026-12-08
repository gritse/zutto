//
//  ConfigReducer.swift
//  Hangar
//

/// Applies an action to the settings the window works with and returns the side effects
/// it calls for. The workspaces reducer hands these actions on to it.
///
/// - Parameters:
///   - config: The settings for the current appearance.
///   - isDark: Whether the system shows the dark appearance, which decides the theme
///     the settings are read for.
/// - Returns: The effects, and whether the person just asked to read the settings again.
///   What else in Hangar's folder is read again then is the window's to say.
nonisolated func configReduce(
    config: inout Config,
    isDark: inout Bool,
    action: ConfigAction
) -> (effects: [ConfigEffect], wasAskedToReload: Bool) {
    (reduce(config: &config, isDark: &isDark, action: action), action == .reloadRequested)
}

private nonisolated func reduce(config: inout Config, isDark: inout Bool, action: ConfigAction) -> [ConfigEffect] {
    switch action {
    case .appearanceChanged(let isNowDark):
        isDark = isNowDark

        return [.load(isDark: isNowDark)]

    case .reloadRequested:
        return [.load(isDark: isDark)]

    case .editRequested:
        return [.edit]

    case .loaded(let loaded):
        config = loaded

        return [.apply(loaded)]
    }
}
