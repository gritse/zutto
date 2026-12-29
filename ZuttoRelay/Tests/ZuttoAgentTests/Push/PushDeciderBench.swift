//
//  PushDeciderBench.swift
//  ZuttoAgentTests
//

import ZuttoRelay
@testable import ZuttoAgent

/// A decider with a clock that moves when the test says so, for the tests of who is told
/// what and when. Moments are seconds after a start, which the decider is told as
/// milliseconds since 1970.
nonisolated struct PushDeciderBench {
    static let start = 1_798_570_000_000

    static let phone = "5C0D1E2F-0000-4000-8000-000000000001"
    static let otherPhone = "5C0D1E2F-0000-4000-8000-000000000002"
    static let session = "8F3A0C52-6B1D-4E7F-9A20-3C5D7E9F1A2B"
    static let otherSession = "9A1B0C52-6B1D-4E7F-9A20-3C5D7E9F1A2C"

    var decider: PushDecider

    /// The decider, with one phone that wants these states from second 0 on.
    init(wanting states: [String] = ["blocked"], delay: Int? = 10) {
        decider = PushDecider(sessions: [Self.session, Self.otherSession])
        _ = take(0, .subscribed(phone: Self.phone, states: states, delay: delay))
    }

    /// A moment as the decider and a record have it.
    static func at(_ seconds: Double) -> Int {
        start + Int((seconds * 1_000).rounded())
    }

    /// Takes something at a second, and hands back what is to be done.
    mutating func take(_ seconds: Double, _ happening: PushHappening) -> [PushOrder] {
        decider.take(happening, at: Self.at(seconds))
    }

    /// Hears the program's own record, with when its states began.
    mutating func hear(_ seconds: Double, _ state: String, _ entered: [String: Double]?, session: String = session) -> [PushOrder] {
        take(seconds, .reported(session: session, records: [Self.record("", state, entered)]))
    }

    /// Hears nothing.
    mutating func pass(_ seconds: Double) -> [PushOrder] {
        take(seconds, .timePassed)
    }

    /// When the decider wants to be asked again, as a second.
    var next: Double? {
        decider.nextLook.map { Double($0 - Self.start) / 1_000 }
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
