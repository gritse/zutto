//
//  PresenceEffect.swift
//  Zutto
//

/// Side effects of knowing whether somebody is at this Mac.
nonisolated enum PresenceEffect: Equatable, Sendable {
    /// Look at it from now on, for as long as the app runs.
    case watch
}
