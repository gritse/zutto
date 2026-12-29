//
//  PushOrder.swift
//  Zutto Agent
//

/// What is to be done about a phone (`PushDecider`).
nonisolated enum PushOrder: Equatable, Sendable {
    /// Send the phone a message about this, and try for as long as it is worth it, until
    /// it is withdrawn. How it ended is said back (`PushHappening.answered`).
    case send(PushNeed, phone: String)

    /// Stop trying to send this: it does not stand any more, or something more urgent
    /// does. Only a message that arrived all the same is said back.
    case withdraw(PushNeed, phone: String)

    /// Forget the phone, and how it is reached.
    case forget(phone: String)
}
