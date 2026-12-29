//
//  PushOutcome.swift
//  Zutto Agent
//

/// How the sending of one message to a phone ended, after every try it was worth.
nonisolated enum PushOutcome: Equatable, Sendable {
    /// The server handed it on.
    case sent

    /// The server knows no way to the phone just now. The phone may come back.
    case unknownAddress

    /// The phone took this machine off: nothing is sent to it any more.
    case removed

    /// Nothing came of it: not reached for as long as is tried, or refused.
    case gaveUp
}
