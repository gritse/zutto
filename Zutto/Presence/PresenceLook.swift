//
//  PresenceLook.swift
//  Zutto
//

/// What a look at this Mac came to, for the agents to be told. The moments are those of a clock
/// that stands still while the Mac sleeps.
nonisolated struct PresenceLook: Equatable, Sendable {
    /// When it was looked at.
    var at: Duration

    /// When the last input was, or `nil` after a sleep, until somebody touches the Mac: what was
    /// before it says nothing of who woke it.
    var lastInput: Duration?

    var areScreensDark = false

    /// Whether it is time to tell every agent, and not only those for which something else changed.
    var isForAll = false
}
