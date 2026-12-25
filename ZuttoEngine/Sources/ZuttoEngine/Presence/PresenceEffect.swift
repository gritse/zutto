//
//  PresenceEffect.swift
//  ZuttoEngine
//

/// Side effects of the app being left.
nonisolated enum PresenceEffect: Equatable, Sendable {
    /// Ask the system for time after the app was left, to close what is open, unless
    /// it is held already. Should the system say that it ends, `backgroundTimeEnds`
    /// comes back.
    case holdBackgroundTime

    /// Give that time back, if it is held: nothing is open any more.
    case giveBackBackgroundTime
}
