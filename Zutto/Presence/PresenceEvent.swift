//
//  PresenceEvent.swift
//  Zutto
//

/// What happens to this Mac that says something of who is there.
nonisolated enum PresenceEvent: Equatable, Sendable {
    /// It is about to sleep: the lid was closed, or nobody used it for long.
    case willSleep

    /// It woke.
    case woke

    /// Its screens went dark, and lit up again.
    case screensSlept
    case screensWoke
}
