//
//  PresenceEffect.swift
//  Zutto
//

/// Side effects of telling the agents what this Mac knows of the person.
nonisolated enum PresenceEffect: Equatable, Sendable {
    /// Look at this Mac now and from now on, as there is an agent to tell.
    case watch

    /// Look at it no more, as there is none.
    case rest

    /// Look at it once more, now or after so long, as there is something to tell.
    case look(after: Duration)

    /// Say what moment it is, as an agent's mark came.
    case timeMarks

    /// The app quits: look a last time, and then say that the agents had long enough to answer.
    /// It is not looked at any more.
    case leave
}
