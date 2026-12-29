//
//  PushOutcome.swift
//  Zutto Agent
//

/// How the sending of one message to a phone ended, after every try it was worth. The words
/// are for whoever is told how the last message went, and for good.
nonisolated enum PushOutcome: String, Codable, Sendable {
    /// The server handed it on.
    case sent

    /// The server knows no way to the phone just now. The phone may come back.
    case unknownAddress = "unknown_address"

    /// The phone took this machine off: nothing is sent to it any more.
    case removed

    /// The server refused the message as this agent made it.
    case refused

    /// The server was not reached, or could not hand it on, for as long as is tried.
    case unreachable

    /// This machine has no certificates to know a server by, so nothing can be sent.
    case noCertificates = "no_certificates"
}
