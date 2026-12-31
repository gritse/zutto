//
//  PushDeciderNextLookTests.swift
//  ZuttoAgentTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// That a decider that is asked only when it wants to be (`nextLook`) decides the same, at
/// the same moments, as one that is asked every second, whatever happens in between, and
/// that it wants to be asked later than now, and only when there is something to do then.
struct PushDeciderNextLookTests {
    private typealias Bench = PushDeciderBench

    @Test(arguments: 1...60)
    func beingAskedWhenItWantsIsEnough(seed: Int) {
        var numbers = PushNumbers(seed)
        var asked = PushDecider(sessions: [Bench.session, Bench.otherSession], at: PushMoment(wall: Bench.start, steady: 0))
        var watched = asked
        var sent = 0

        // How far the wall clock was set back in all.
        var back = 0

        for second in 1...3_000 {
            let isSetBack = numbers.isOnce(in: 1_000)

            back += isSetBack ? numbers.number(1...2_000) : 0

            let now = PushMoment(wall: Bench.start + (second - back) * 1_000, steady: second * 1_000)
            var happenings = second == 1 ? [Self.subscribed(Bench.phone, with: &numbers)] : []

            if isSetBack {
                happenings.append(.timePassed)
            }

            if numbers.isOnce(in: 8) {
                happenings.append(Self.happening(at: now.wall, reports: asked.reports, with: &numbers))
            }

            var askedOrders: [PushOrder] = []
            var watchedOrders: [PushOrder] = []

            for happening in happenings {
                askedOrders += asked.take(happening, at: now)
                watchedOrders += watched.take(happening, at: now)
            }

            watchedOrders += watched.take(.timePassed, at: now)

            if let next = asked.nextLook, next <= now.steady {
                let phones = asked.phones
                let orders = asked.take(.timePassed, at: now)

                // It never asks to be asked for nothing.
                #expect(!orders.isEmpty || asked.phones != phones || !happenings.isEmpty, "second \(second)")
                askedOrders += orders
            }

            #expect(asked.nextLook.map { $0 > now.steady } ?? true, "second \(second)")
            #expect(asked.nextLook == watched.nextLook, "second \(second)")
            #expect(askedOrders == watchedOrders, "second \(second)")
            #expect(asked.phones == watched.phones, "second \(second)")
            // And says why at the same moment; that somebody left is only found out later.
            #expect(asked.takeNews().filter(Self.isDecision) == watched.takeNews().filter(Self.isDecision), "second \(second)")

            guard askedOrders == watchedOrders else {
                return
            }

            // Every message arrives at once.
            for case .send(let need, let phone) in askedOrders {
                #expect(asked.take(.answered(need, phone: phone, .sent), at: now) == [])
                #expect(watched.take(.answered(need, phone: phone, .sent), at: now) == [])
                sent += 1
            }
        }

        #expect(sent > 0)
    }

    private static func isDecision(_ news: PushNews) -> Bool {
        switch news.what {
        case .seen, .dropped, .sending, .withdrawn, .ended, .asked, .forgotten, .began: true
        default: false
        }
    }

    /// Now and then something: a state, a phone, an app, a connection, a lost watch, a wake.
    private static func happening(at wall: Int, reports: Int, with numbers: inout PushNumbers) -> PushHappening {
        let session = numbers.one(of: [Bench.session, Bench.otherSession])
        let began = wall - numbers.number(0...3) * 1_000

        func record(_ id: String, _ state: String) -> CatalogProgramStatus {
            CatalogProgramStatus(id: id, state: state, app: "claude", entered: state == "done" ? ["working": began - 1_000, "done": began] : [state: began])
        }

        switch numbers.number(0...19) {
        case 0...3:
            return .reported(session: session, records: [record("", numbers.one(of: ["blocked", "error", "working"]))])

        case 4...5:
            return .reported(session: session, records: [record("", "done")])

        case 6:
            return .reported(session: session, records: [record("", "done"), record("task", "blocked")])

        case 7...12:
            return said(reports: reports, with: &numbers)

        case 13:
            return .hungUp(connection: numbers.number(1...6))

        case 14:
            return .watchLost(session: session)

        case 15:
            return .ended(session: session)

        case 16:
            return .unsubscribed(phone: Bench.otherPhone)

        case 17:
            return .woke

        default:
            return subscribed(numbers.one(of: [Bench.phone, Bench.otherPhone]), with: &numbers)
        }
    }

    private static func said(reports: Int, with numbers: inout PushNumbers) -> PushHappening {
        let kind = numbers.one(of: [CatalogClient.mac, CatalogClient.mac, CatalogClient.iphone, "ipad"])
        var client = CatalogClient(app: nil, kind: kind)

        client.facts[CatalogClient.idle] = numbers.isOnce(in: 6) ? nil : .secondsAgo(numbers.number(0...200))
        client.facts[CatalogClient.front] = numbers.isOnce(in: 6) ? nil : .flag(numbers.isOnce(in: 2))
        client.visible = [Bench.session, Bench.otherSession].filter { _ in numbers.isOnce(in: 2) }
        client.away = numbers.one(of: [nil, nil, nil, nil, CatalogClient.quit, CatalogClient.sleep])

        let heard = PushHeard(
            now: numbers.isOnce(in: 6) ? nil : numbers.number(max(reports - 2, 0)...reports),
            input: numbers.isOnce(in: 6) ? nil : numbers.number(max(reports - 4, 0)...reports)
        )

        return .said(client, app: "\(kind)-\(numbers.number(1...2))", kind: kind, heard: heard, connection: numbers.number(1...6))
    }

    /// Rules of any kind, or none.
    private static func subscribed(_ phone: String, with numbers: inout PushNumbers) -> PushHappening {
        var rules: CatalogPushRules?

        if !numbers.isOnce(in: 4) {
            rules = CatalogPushRules(settle: numbers.one(of: [nil, 0, 10, 45]), states: [:])

            for state in ["blocked", "error", "done"] {
                let acts = CatalogPushRules.Act.allCases
                let seen = CatalogPushRules.Seen.allCases

                rules?.states?[state] = CatalogPushRules.State(
                    wait: numbers.number(0...60),
                    active: numbers.isOnce(in: 3) ? ["mac": [["idle": .within(numbers.number(10...100)), "front": .isSo(true)]], "iphone": [[:]]] : nil,
                    longest: numbers.isOnce(in: 3) ? numbers.number(0...300) : nil,
                    whileActive: ["mac": numbers.one(of: acts), "iphone": numbers.one(of: acts), "ipad": numbers.one(of: acts)],
                    seen: ["mac": numbers.one(of: seen), "iphone": numbers.one(of: seen)]
                )
            }

            if numbers.isOnce(in: 2) {
                let entries: [CatalogPushRules.App.Entry] = [["idle": .within(numbers.number(10...200))], ["idle": .within(90), "front": .isSo(true)], ["front": .isSo(false)], [:]]

                rules?.apps = ["mac": CatalogPushRules.App(active: entries.filter { _ in numbers.isOnce(in: 2) }, silent: numbers.number(30...200), gone: numbers.number(0...60))]
                rules?.apps?["ipad"] = CatalogPushRules.App(active: [["idle": .within(60)]])
            }
        }

        return .subscribed(phone: phone, states: numbers.one(of: [["blocked", "done", "error"], ["blocked", "done"], ["done"]]), rules: rules, isReachedAnew: numbers.isOnce(in: 3))
    }
}
