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
    case subscribed(phone: String, states: [String], rules: CatalogPushRules? = nil, isReachedAnew: Bool)

    /// A phone wants nothing any more.
    case unsubscribed(phone: String)

    /// The holder of a session told what the program in it reports, all of its records.
    case reported(session: String, records: [CatalogProgramStatus])

    /// The watch on a session's holder was lost while the holder runs.
    case watchLost(session: String)

    /// A session ended, or is closed.
    case ended(session: String)

    /// An app said what it knows of itself, on this connection to the agent: of two connections
    /// the one with the higher number is the newer one. `heard` is what the app had heard, as the
    /// agent reads it in its marks.
    case said(CatalogClient, app: String, kind: String, heard: PushHeard = PushHeard(), connection: Int)

    /// A connection on which an app said something ended.
    case hungUp(connection: Int)

    /// The machine slept, and is awake again.
    case woke

    /// The sending of a message ended: of one about a need, or of one without, which the
    /// person asked for to see that messages arrive.
    case answered(PushNeed?, phone: String, PushOutcome)

    /// Nothing but time: what `PushDecider.nextLook` asked for.
    case timePassed
}
