//
//  UpdateCheckKind.swift
//  Zutto
//

/// Who asked for a look at the appcast.
nonisolated enum UpdateCheckKind: Sendable {
    /// The person, with "Check for Updates…".
    case byHand

    /// Sparkle, by itself: its daily schedule, or the look it takes when the channels
    /// changed since the last one.
    case scheduled
}
