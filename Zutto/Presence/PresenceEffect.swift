//
//  PresenceEffect.swift
//  Zutto
//

/// Side effects of knowing whether somebody is at this Mac.
nonisolated enum PresenceEffect: Equatable, Sendable {
    /// Look at it now and from now on, as there is an agent to tell, or one more.
    case watch

    /// Look at it no more, as there is none.
    case rest
}
