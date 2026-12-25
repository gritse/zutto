//
//  ConfigReducer.swift
//  Zutto
//

/// Applies an action to the settings the window works with and returns the side effects
/// it calls for. The workspaces reducer hands these actions on to it.
///
/// - Parameters:
///   - config: The settings for the current appearance.
///   - isDark: Whether the system shows the dark appearance, which decides the theme
///     the settings are read for.
///   - openFailure: Why the config could not be opened for editing, while the window
///     says so.
/// - Returns: The effects, and whether the person just asked to read the settings again.
///   What else in Zutto's folder is read again then is the window's to say.
nonisolated func configReduce(
    config: inout Config,
    isDark: inout Bool,
    openFailure: inout String?,
    action: ConfigAction
) -> (effects: [ConfigEffect], wasAskedToReload: Bool) {
    let effects = reduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: action)

    return (effects, action == .reloadRequested)
}

private nonisolated func reduce(
    config: inout Config,
    isDark: inout Bool,
    openFailure: inout String?,
    action: ConfigAction
) -> [ConfigEffect] {
    switch action {
    case .appearanceChanged(let isNowDark):
        isDark = isNowDark

        return [.load(isDark: isNowDark)]

    case .reloadRequested:
        return [.load(isDark: isDark)]

    case .openRequested:
        return [.open]

    case .openFailed(let message):
        openFailure = message

        return []

    case .openFailureDismissed:
        openFailure = nil

        return []

    case .loaded(let loaded):
        // A file that is there and could not be read says nothing: the settings stay
        // as they were, and are marked, so that no agent is told them as read. They
        // are applied again, as the appearance may be another now.
        guard !loaded.couldNotBeRead else {
            config.couldNotBeRead = true

            return [.apply(config)]
        }

        config = loaded

        return [.apply(loaded)]
    }
}
