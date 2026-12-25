//
//  PresenceEffect.swift
//  ZuttoEngine
//

/// Side effects of the app being left, and of the network changing under it.
nonisolated enum PresenceEffect: Equatable, Sendable {
    /// Ask the system for time after the app was left, to close what is open, unless
    /// it is held already. Should the system say that it ends, `backgroundTimeEnds`
    /// comes back.
    case holdBackgroundTime

    /// Give that time back, if it is held: nothing is open any more.
    case giveBackBackgroundTime

    /// Tell whoever waits by the engine's time that the phone's network changed
    /// (`RetryTiming.onWake`): an agent that waits to be tried again is tried at
    /// once, and one that looks connected is asked at once whether it still is.
    case tellOfTheNetwork
}
