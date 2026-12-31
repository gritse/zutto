//
//  PushDeciderBench.swift
//  ZuttoAgentTests
//

import ZuttoRelay
@testable import ZuttoAgent

/// A decider with a clock that moves when the test says so, for the tests of who is told
/// what and when. Moments are seconds after a start, which the decider is told by both of its
/// clocks. A moment before the last one is the wall clock that was set back, with no time gone by.
nonisolated struct PushDeciderBench {
    static let start = 1_798_570_000_000

    static let phone = "5C0D1E2F-0000-4000-8000-000000000001"
    static let otherPhone = "5C0D1E2F-0000-4000-8000-000000000002"
    static let session = "8F3A0C52-6B1D-4E7F-9A20-3C5D7E9F1A2B"
    static let otherSession = "9A1B0C52-6B1D-4E7F-9A20-3C5D7E9F1A2C"

    var decider: PushDecider

    /// The last moment, as a second and by the steady clock.
    private var last = -1_000.0
    private var steady = 0

    /// The decider of an agent that started long ago, with one phone that wants these states
    /// from second 0 on.
    init(wanting states: [String] = ["blocked"], delay: Int? = 10) {
        decider = PushDecider(sessions: [Self.session, Self.otherSession], at: PushMoment(wall: Self.at(-1_000), steady: 0))
        _ = subscribe(0, states, delay: delay)
    }

    /// Has a phone ask to be told of these states.
    mutating func subscribe(_ seconds: Double, _ states: [String], delay: Int? = 10, phone: String = phone, isReachedAnew: Bool = false) -> [PushOrder] {
        take(seconds, .subscribed(phone: phone, states: states, rules: .waiting(delay), isReachedAnew: isReachedAnew))
    }

    /// Has the agent start again: all it has is what was kept.
    mutating func startAgain(_ seconds: Double, sessions: Set<String> = [session]) {
        decider = PushDecider(phones: decider.phones, sessions: sessions, at: moment(seconds))
    }

    /// A moment as the decider and a record have it.
    static func at(_ seconds: Double) -> Int {
        start + Int((seconds * 1_000).rounded())
    }

    /// A moment by both clocks.
    mutating func moment(_ seconds: Double) -> PushMoment {
        steady += max(Self.at(seconds) - Self.at(last), 0)
        last = seconds

        return PushMoment(wall: Self.at(seconds), steady: steady)
    }

    /// Takes something at a second, and hands back what is to be done. An app that says nothing of
    /// what it heard is one that hears everything at once.
    mutating func take(_ seconds: Double, _ happening: PushHappening) -> [PushOrder] {
        let moment = moment(seconds)

        return decider.take(Self.hearingAtOnce(happening, from: decider, at: moment), at: moment)
    }

    /// What an app says, with what it had heard by then where every word takes no time.
    static func hearingAtOnce(_ happening: PushHappening, from decider: PushDecider, at now: PushMoment) -> PushHappening {
        guard case .said(let client, let app, let kind, PushHeard(), let connection) = happening else {
            return happening
        }

        var heard = PushHeard(now: decider.lastReport(before: now.steady))

        if case .secondsAgo(let seconds) = client.facts[CatalogClient.idle] {
            heard.input = decider.lastReport(before: now.steady - seconds * 1_000)
        }

        return .said(client, app: app, kind: kind, heard: heard, connection: connection)
    }

    /// What a Mac says of itself, whose last input was so many seconds ago: by the usual rules
    /// somebody is there until two minutes after it.
    static func mac(_ app: String = "a", idle: Int = 0, front: Bool? = nil, visible: [String] = [], on connection: Int = 1) -> PushHappening {
        var facts = [CatalogClient.idle: CatalogClient.Fact.secondsAgo(idle)]

        facts[CatalogClient.front] = front.map { .flag($0) }

        return .said(CatalogClient(facts: facts, visible: visible), app: app, kind: CatalogClient.mac, connection: connection)
    }

    /// The last a Mac says: it is quit, or it goes to sleep.
    static func macGoes(_ app: String = "a", idle: Int = 0, _ why: String = CatalogClient.quit, on connection: Int = 1) -> PushHappening {
        .said(CatalogClient(facts: [CatalogClient.idle: .secondsAgo(idle)], away: why), app: app, kind: CatalogClient.mac, connection: connection)
    }

    /// What the app on an iPhone, or on another phone, says of itself: whether it is in front, and
    /// with which tabs.
    static func iphone(
        _ visible: [String] = [],
        front: Bool = true,
        app: String = "i",
        kind: String = CatalogClient.iphone,
        on connection: Int = 2
    ) -> PushHappening {
        .said(CatalogClient(facts: [CatalogClient.front: .flag(front)], visible: visible), app: app, kind: kind, connection: connection)
    }

    /// Hears the program's own record, with when its states began.
    mutating func hear(_ seconds: Double, _ state: String, _ entered: [String: Double]?, session: String = session) -> [PushOrder] {
        take(seconds, .reported(session: session, records: [Self.record("", state, entered)]))
    }

    /// Hears nothing.
    mutating func pass(_ seconds: Double) -> [PushOrder] {
        take(seconds, .timePassed)
    }

    /// The last moment by the steady clock.
    var steadyNow: Int {
        steady
    }

    /// When the decider wants to be asked again, as a second.
    var next: Double? {
        decider.nextLook.map { Double(Self.at(last) - Self.start + $0 - steady) / 1_000 }
    }

    static func record(_ id: String, _ state: String, _ entered: [String: Double]?) -> CatalogProgramStatus {
        CatalogProgramStatus(id: id, state: state, app: "claude-code", entered: entered?.mapValues { at($0) })
    }

    static func need(_ state: PushNeed.State, _ began: Double, record: String = "", session: String = session) -> PushNeed {
        PushNeed(session: session, record: record, state: state, began: at(began))
    }

    /// The order to send it to the first phone.
    static func send(_ state: PushNeed.State, _ began: Double, record: String = "", session: String = session, to phone: String = phone) -> PushOrder {
        .send(need(state, began, record: record, session: session), phone: phone)
    }

    static func withdraw(_ state: PushNeed.State, _ began: Double, record: String = "", to phone: String = phone) -> PushOrder {
        .withdraw(need(state, began, record: record), phone: phone)
    }

    /// The word that a message arrived.
    static func sent(_ state: PushNeed.State, _ began: Double, record: String = "", session: String = session, to phone: String = phone) -> PushHappening {
        .answered(need(state, began, record: record, session: session), phone: phone, .sent)
    }
}

nonisolated extension CatalogPushRules {
    /// The usual rules, but for how long each state has to last, and how long after somebody left
    /// a phone is told; none at all without the first.
    static func waiting(_ seconds: Int?, settle: Int? = nil) -> CatalogPushRules? {
        seconds.map { wait in
            CatalogPushRules(settle: settle, states: ["blocked": State(wait: wait), "error": State(wait: wait), "done": State(wait: wait)])
        }
    }
}

nonisolated extension PushDecider {
    /// The last report before the first one of something that began at a moment or later: what an
    /// app had heard by then, if every word took no time.
    fileprivate func lastReport(before moment: Int) -> Int {
        let later = sessions.values.flatMap(\.records.values).flatMap(\.standing.values).filter { $0.start >= moment }

        return later.map { $0.report - 1 }.min() ?? reports
    }
}
