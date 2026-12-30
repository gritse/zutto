//
//  PushDeciderNextLookTests.swift
//  ZuttoAgentTests
//

import Testing
import ZuttoRelay
@testable import ZuttoAgent

/// That a decider that is asked only when it wants to be (`nextLook`) decides the same, at
/// the same moments, as one that is asked every second, whatever happens in between, and
/// that it wants to be asked later than now, and only when there is something to do then.
struct PushDeciderNextLookTests {
    /// Numbers that are the same at each run.
    private struct Numbers: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407

            return state ^ (state >> 29)
        }
    }

    private typealias Bench = PushDeciderBench

    @Test(arguments: 1...40)
    func beingAskedWhenItWantsIsEnough(seed: Int) {
        var numbers = Numbers(state: UInt64(seed))
        var asked = Bench(wanting: ["blocked", "done"])
        var watched = asked
        var sent: [String] = []

        for second in 1...3_000 {
            let now = Double(second)
            let happenings = Self.happenings(at: now, with: &numbers)
            var askedOrders: [PushOrder] = []
            var watchedOrders: [PushOrder] = []

            for happening in happenings {
                askedOrders += asked.take(now, happening)
                watchedOrders += watched.take(now, happening)
            }

            watchedOrders += watched.pass(now)

            if let next = asked.next, next <= now {
                let phones = asked.decider.phones
                let orders = asked.pass(now)

                // It never asks to be asked for nothing.
                #expect(!orders.isEmpty || asked.decider.phones != phones || !happenings.isEmpty, "second \(second)")
                askedOrders += orders
            }

            #expect(asked.next.map { $0 > now } ?? true, "second \(second)")

            #expect(askedOrders == watchedOrders, "second \(second)")
            #expect(asked.decider.phones == watched.decider.phones, "second \(second)")

            // Every message arrives at once.
            for case .send(let need, let phone) in askedOrders {
                #expect(asked.take(now, .answered(need, phone: phone, .sent)) == [])
                #expect(watched.take(now, .answered(need, phone: phone, .sent)) == [])
                sent.append("\(phone) \(need)")
            }
        }

        #expect(!sent.isEmpty)
    }

    /// Now and then something: a state, a phone, somebody at the Mac, a lost watch.
    private static func happenings(at now: Double, with numbers: inout Numbers) -> [PushHappening] {
        guard Int.random(in: 0..<12, using: &numbers) == 0 else {
            return []
        }

        let session = Bool.random(using: &numbers) ? Bench.session : Bench.otherSession

        switch Int.random(in: 0..<12, using: &numbers) {
        case 0..<3:
            return [.reported(session: session, records: [Bench.record("", "blocked", ["blocked": now])])]

        case 3..<5:
            return [.reported(session: session, records: [Bench.record("", "done", ["working": now - 1, "done": now])])]

        case 5:
            let task = Bench.record("task", "blocked", ["blocked": now])

            return [.reported(session: session, records: [Bench.record("", "done", ["working": now - 1, "done": now]), task])]

        case 6:
            return [.reported(session: session, records: [Bench.record("", "working", ["working": now])])]

        case 7:
            return [.present(zutto: "a", seconds: Int.random(in: 0...200, using: &numbers), idle: Int.random(in: 0...200, using: &numbers))]

        case 8:
            return [.watchLost(session: session)]

        case 9:
            return [.ended(session: session)]

        case 10:
            return [.unsubscribed(phone: Bench.otherPhone)]

        default:
            return [.subscribed(phone: Bench.otherPhone, states: ["blocked"], delay: Int.random(in: 0...90, using: &numbers), isReachedAnew: Bool.random(using: &numbers))]
        }
    }
}
