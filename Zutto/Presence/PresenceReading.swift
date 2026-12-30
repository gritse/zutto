//
//  PresenceReading.swift
//  Zutto
//

/// What the system says in one moment of whether somebody uses this Mac (`UserPresence`).
nonisolated struct PresenceReading: Equatable, Sendable {
    /// How long ago the last input was: a key, the mouse, the trackpad.
    ///
    /// Whether the time the Mac slept is in it, Apple does not say: nothing here depends on
    /// it (`PresenceLooks`).
    var sinceInput: Duration

    /// How long the Mac was awake, and how long it slept, since some moment.
    var awake: Duration
    var asleep: Duration
}
