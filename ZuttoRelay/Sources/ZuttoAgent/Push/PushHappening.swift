//
//  PushHappening.swift
//  Zutto Agent
//

import ZuttoRelay

/// What a decision about telling a phone can follow from (`PushDecider`).
nonisolated enum PushHappening: Equatable, Sendable {
    /// A phone said what it wants to be told, the first time or anew. Where the way to it is
    /// another one than before, another address or another key, what is on its way goes the
    /// old one, and is sent again.
    case subscribed(phone: String, states: [String], delay: Int?, isReachedAnew: Bool)

    /// A phone wants nothing any more.
    case unsubscribed(phone: String)

    /// The holder of a session told what the program in it reports, all of its records.
    case reported(session: String, records: [CatalogProgramStatus])

    /// The watch on a session's holder was lost while the holder runs.
    case watchLost(session: String)

    /// A session ended, or is closed.
    case ended(session: String)

    /// A Zutto says that somebody is at its Mac for so many seconds from now, or with 0 that
    /// nobody is. It is the Mac the agent runs on, or another one, whose Zutto shows this
    /// machine's tabs: either way the person sees what they would be told. Their last input
    /// there was `idle` seconds ago.
    case present(zutto: String, seconds: Int, idle: Int = 0)

    /// The machine slept, and is awake again.
    case woke

    /// The sending of a message ended: of one about a need, or of one without, which the
    /// person asked for to see that messages arrive.
    case answered(PushNeed?, phone: String, PushOutcome)

    /// Nothing but time: what `PushDecider.nextLook` asked for.
    case timePassed
}
