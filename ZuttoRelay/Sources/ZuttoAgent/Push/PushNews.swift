//
//  PushNews.swift
//  Zutto Agent
//

import ZuttoRelay

/// Something the decider found out or did that says why a phone was told, or why it was not: what
/// `PushLog` writes down. Each is said once, when it begins, and not at each look.
nonisolated struct PushNews: Equatable, Sendable {
    /// When it was, by the steady clock (`PushMoment.steady`): that somebody left is found out at
    /// the next look, which can be later.
    let at: Int

    let what: What

    enum What: Equatable, Sendable {
        /// The agent started, or the machine woke: nothing is told for a while.
        case started
        case woke

        /// A phone asks to be told, of these states and by these rules, as they were kept: ones that
        /// are too long are none. Or it is told nothing any more.
        case asked(phone: String, states: [String], rules: CatalogPushRules?, areTooLong: Bool)
        case forgotten(phone: String)

        /// An app counts from now on as one at which somebody is, or does not any more, by the
        /// rules of these phones.
        case isThere(Who, phones: [String])
        case isNotThere(Who, Left, phones: [String])

        /// A program came to something that a phone wants to hear of, and it is over before
        /// every phone was told.
        case began(PushNeed)
        case over(PushNeed)

        /// The phone does not ask to be told of this state.
        case notAsked(PushNeed, phone: String)

        /// It is not told for now, as these hold it, or as the agent started or woke a moment ago.
        case held(PushNeed, phone: String, by: [Who])
        case waits(PushNeed, phone: String)

        /// Nothing holds it any more, and it is told in so many milliseconds, if nobody comes back.
        case freed(PushNeed, phone: String, settle: Int)

        /// It is not told at all: it was seen, or is dropped by the phone's rules.
        case seen(PushNeed, phone: String, at: Who, by: PushRules.Seen)
        case dropped(PushNeed, phone: String, at: Who)

        /// It is told now, so many milliseconds after it began, and whether that is though somebody
        /// is there, as the phone wants no message held for longer.
        case sending(PushNeed, phone: String, after: Int, isLongest: Bool)
        case withdrawn(PushNeed, phone: String, Withdrawn)

        /// How a message ended: of a need, or one the person asked for as a test.
        case ended(PushNeed?, phone: String, PushOutcome)
    }

    /// Whether it says of a phone that it comes or goes, which is of use also where there is no
    /// phone any more.
    var isAboutAPhone: Bool {
        switch what {
        case .asked, .forgotten: true
        default: false
        }
    }

    /// An app, with what it said last that matters.
    struct Who: Equatable, Sendable {
        let app: String
        let kind: String

        /// How long ago the last input was, in milliseconds, where the app says it, and whether it
        /// holds only what is on its screen.
        var sinceInput: Int?
        var isByItsScreen = false
    }

    /// Why an app does not count any more.
    enum Left: Equatable, Sendable {
        case quit
        case slept

        /// Its connection ended so many milliseconds before, or nothing came for as long.
        case lost(Int)
        case silent(Int)

        /// There was no input for as long, or what the app says does not fit the rules, as that it
        /// is not in front.
        case idle(Int)
        case facts
    }

    /// Why a message was taken back.
    enum Withdrawn: Equatable, Sendable {
        case over
        case isBack
        case seen
        case moreUrgent
        case otherwiseReached
    }
}
