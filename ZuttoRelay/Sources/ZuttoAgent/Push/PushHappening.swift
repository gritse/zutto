//
//  PushHappening.swift
//  Zutto Agent
//

import ZuttoRelay

/// What a decision about telling a phone can follow from (`PushDecider`).
nonisolated enum PushHappening: Equatable, Sendable {
    /// A phone said what it wants to be told, the first time or anew.
    case subscribed(phone: String, states: [String], delay: Int?)

    /// A phone wants nothing any more.
    case unsubscribed(phone: String)

    /// The holder of a session told what the program in it reports, all of its records.
    case reported(session: String, records: [CatalogProgramStatus])

    /// The watch on a session's holder was lost while the holder runs.
    case watchLost(session: String)

    /// A session ended, or is closed.
    case ended(session: String)

    /// A Zutto on this Mac says that somebody is at the Mac for so many seconds from now,
    /// or with 0 that nobody is.
    case present(zutto: String, seconds: Int)

    /// The sending of a message ended.
    case answered(PushNeed, phone: String, PushOutcome)

    /// Nothing but time: what `PushDecider.nextLook` asked for.
    case timePassed
}
