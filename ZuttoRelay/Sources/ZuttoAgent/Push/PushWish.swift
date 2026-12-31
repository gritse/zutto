//
//  PushWish.swift
//  Zutto Agent
//

import ZuttoRelay

/// What one phone asked to be told, and what it was told already: all the agent keeps of it
/// between two runs to decide by (`PushDecider`). How the phone is reached is not in it.
nonisolated struct PushWish: Equatable, Sendable {
    /// What a phone was told: of each session, by the record and the state, when the state
    /// that was told began.
    typealias Told = [String: [String: [String: Int]]]

    /// The phone's id for this machine.
    let phone: String

    /// The states it wants to be told of, by their names. One that is not known here does
    /// nothing, and is kept for an agent that knows it.
    private(set) var states: [String]

    /// The rules it handed over, as it wrote them, for the file, and what the agent goes by.
    private(set) var sent: CatalogPushRules?
    private(set) var rules: PushRules

    /// When the phone began to want each state, in milliseconds since 1970: only what
    /// began later is told, or a state that is switched on would bring a message for
    /// every tab that went into it last week.
    var since: [String: Int]

    /// What it was told, or was tried to be told for as long as is tried. It is the
    /// phone's own: what one phone was told, another with a longer wait was not yet.
    var told: Told

    /// Since when the server has known no way to the phone, without a message that
    /// arrived between, or `nil`.
    var missingSince: Int?

    /// When it last asked to be told, to a day: a phone asks at each connection, and the
    /// file is not written for each. It never goes back, whatever the clock does. `nil` for one
    /// kept without it.
    var asked: Int?

    /// How much later than the last a phone asks for it to be noted anew.
    static let askedStep = 24 * 3_600_000

    init(
        phone: String,
        states: [String],
        rules: CatalogPushRules?,
        since: [String: Int],
        told: Told = [:],
        missingSince: Int? = nil,
        asked: Int? = nil
    ) {
        self.phone = phone
        self.states = states
        sent = Self.kept(rules)
        self.rules = PushRules(rules)
        self.since = since
        self.told = told
        self.missingSince = missingSince
        self.asked = asked
    }

    /// A phone that asks for the first time: what stands already is not told.
    init(phone: String, states: [String], rules: CatalogPushRules?, at now: Int) {
        self.init(phone: phone, states: states, rules: rules, since: Dictionary(states.map { ($0, now) }) { first, _ in first }, asked: now)
    }

    /// Takes what the phone asks for now in place of what it asked for before. A state it
    /// wanted already keeps its beginning, and one that is new begins now. A phone that
    /// asks is there: the server knows a way to it, or is about to.
    mutating func change(to states: [String], rules: CatalogPushRules?, at now: Int) {
        since = Dictionary(states.map { ($0, since[$0] ?? now) }) { first, _ in first }
        self.states = states
        sent = Self.kept(rules)
        self.rules = PushRules(rules)
        missingSince = nil

        if asked.map({ now - $0 >= Self.askedStep }) ?? true {
            asked = now
        }
    }

    /// Whether the phone wants to be told this, and was not yet. What it was told is
    /// compared for the same moment, never for a later one, so that a clock that was set
    /// back hides nothing.
    func wants(_ need: PushNeed) -> Bool {
        guard states.contains(need.state.rawValue), let since = since[need.state.rawValue] else {
            return false
        }

        return need.began > since && told[need.session]?[need.record]?[need.state.rawValue] != need.began
    }

    /// Notes that the phone was told, or is not tried to be told any more.
    mutating func note(_ need: PushNeed) {
        told[need.session, default: [:]][need.record, default: [:]][need.state.rawValue] = need.began
    }

    /// Rules that are too long count as none, and are not written down.
    private static func kept(_ rules: CatalogPushRules?) -> CatalogPushRules? {
        rules.flatMap { $0.fits ? $0 : nil }
    }
}
