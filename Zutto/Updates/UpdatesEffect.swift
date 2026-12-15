//
//  UpdatesEffect.swift
//  Zutto
//

/// What the window asks of the updater.
nonisolated enum UpdatesEffect: Equatable, Sendable {
    /// Go by these settings. The first time, the updater starts.
    case apply(UpdateSettings)

    /// Look for a new version now, for the person, who is shown what is found.
    case check
}
