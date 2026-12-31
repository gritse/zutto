//
//  PresenceAction.swift
//  Zutto
//

/// What the window hears of who is at this Mac.
nonisolated enum PresenceAction: Equatable, Sendable {
    /// It was looked at, and there may be something to tell the agents.
    case looked(PresenceLook)

    /// The Mac is about to sleep.
    case fallingAsleep(PresenceLook)

    /// The app quits.
    case leaving(PresenceLook)

    /// The agents had long enough to answer that they heard it.
    case goodbyeOver

    /// The moment it is, which was asked for as an agent's mark came (`HeardMarks`).
    case marksCame(at: Duration)
}
