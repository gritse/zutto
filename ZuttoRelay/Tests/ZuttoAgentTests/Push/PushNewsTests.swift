//
//  PushNewsTests.swift
//  ZuttoAgentTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// What the log says of why a phone was told, or was not: each reason once, as a person reads it.
struct PushNewsTests {
    private typealias Bench = PushDeciderBench

    private static let mac = "9A0E1234-0000-4000-8000-000000000001"
    private static let otherMac = "4B7C5678-0000-4000-8000-000000000001"
    private static let iphone = "77AA0000-0000-4000-8000-000000000001"

    /// A decider that is asked whenever it wants to be, and everything it says, with the second.
    private struct Evening {
        var bench: Bench
        var lines: [String] = []

        init(rules: CatalogPushRules? = nil, states: [String] = ["blocked", "error", "done"]) {
            bench = Bench(wanting: [])
            _ = bench.take(0, .unsubscribed(phone: Bench.phone))
            _ = bench.decider.takeNews()
            _ = bench.take(1, .subscribed(phone: Bench.phone, states: states, rules: rules, isReachedAnew: false))
            write(1)
        }

        /// Something happens at a second; every message arrives two seconds after it was sent.
        mutating func at(_ second: Double, _ happening: PushHappening? = nil) {
            while let next = bench.next, next < second {
                follow(bench.pass(next), next)
            }

            follow(bench.take(second, happening ?? .timePassed), second)
        }

        private mutating func follow(_ orders: [PushOrder], _ second: Double) {
            write(second)

            for case .send(let need, let phone) in orders where isDelivered {
                follow(bench.take(second + 2, .answered(need, phone: phone, .sent)), second + 2)
            }
        }

        var isDelivered = true

        private mutating func write(_ second: Double) {
            let count = bench.decider.phones.count
            let now = bench.steadyNow

            for news in bench.decider.takeNews() {
                let ago = Double(now - news.at) / 1_000

                lines += news.lines(phoneCount: count).map { "\(Int((second - ago).rounded())) \($0)" }
            }
        }

        /// What was said since the last time.
        mutating func said() -> [String] {
            defer {
                lines = []
            }

            return lines
        }
    }

    private static func tab(_ state: String, _ second: Double, session: String = Bench.session) -> PushHappening {
        .reported(session: session, records: [Bench.record("", state, ["working": second - 60].merging([state: second]) { $1 })])
    }

    /// The person types at the Mac, a tab finishes, and another one asks; they leave, and are told
    /// of the question alone.
    @Test func eveningAtTheMac() {
        var evening = Evening()

        #expect(evening.said() == ["1 phone 5C0D1E2F asks to be told when a tab needs you, failed or finished, by the usual rules"])

        evening.at(100, Bench.mac(Self.mac))
        evening.at(110, Self.tab("done", 110))
        #expect(evening.said() == [
            "100 the Mac 9A0E1234 is in use, last input 0 s ago",
            "110 tab 8F3A0C52 finished",
            "110 tab 8F3A0C52 finished, and phone 5C0D1E2F is not told for now: the Mac 9A0E1234 is in use, last input 10 s ago",
        ])

        evening.at(120, Bench.mac(Self.mac, idle: 3))
        #expect(evening.said() == ["120 tab 8F3A0C52 finished, and phone 5C0D1E2F is not told: somebody used the Mac 9A0E1234 after it heard of it"])

        evening.at(130, Self.tab("blocked", 130, session: Bench.otherSession))
        evening.at(140, Bench.mac(Self.mac))
        evening.at(400)
        #expect(evening.said() == [
            "130 tab 9A1B0C52 needs you",
            "130 tab 9A1B0C52 needs you, and phone 5C0D1E2F is not told for now: the Mac 9A0E1234 is in use, last input 13 s ago",
            "260 the Mac 9A0E1234 is not in use any more: no input for 120 s",
            "260 tab 9A1B0C52 needs you: nobody is there any more, and phone 5C0D1E2F is told in 10 s, if nobody comes back",
            "270 tab 9A1B0C52 needs you: phone 5C0D1E2F is told now, 140 s after it began",
            "272 tab 9A1B0C52 needs you: the message to phone 5C0D1E2F is with the push server, which hands it to the phone",
        ])
    }

    /// The reasons for which an app does not count any more, each at its moment.
    @Test func reasonsToHaveLeft() {
        func left(_ last: (inout Evening) -> Void) -> [String] {
            var evening = Evening()

            evening.at(100, Bench.mac(Self.mac))
            _ = evening.said()
            last(&evening)
            evening.at(900)

            return evening.said()
        }

        #expect(left { $0.at(130, Bench.macGoes(Self.mac)) } == ["130 the Mac 9A0E1234 quit Zutto"])
        #expect(left { $0.at(130, Bench.macGoes(Self.mac, CatalogClient.sleep)) } == ["130 the Mac 9A0E1234 went to sleep"])
        #expect(left { $0.at(130, .hungUp(connection: 1)) } == ["150 the Mac 9A0E1234 is gone: its connection ended 20 s before"])
        #expect(left { $0.at(300) } == ["220 the Mac 9A0E1234 is not in use any more: no input for 120 s"])
        #expect(left { $0.at(300, Bench.mac(Self.mac, idle: 200)) } == ["220 the Mac 9A0E1234 is not in use any more: no input for 120 s"])

        var evening = Evening()

        evening.at(100, Bench.iphone([], app: Self.iphone))
        evening.at(110, Bench.iphone(front: false, app: Self.iphone))
        evening.at(120, Bench.iphone([], app: Self.iphone))
        evening.at(300, .timePassed)
        #expect(Array(evening.said().dropFirst()) == [
            "100 the iPhone 77AA0000 has the app open",
            "110 the iPhone 77AA0000 has the app open no more",
            "120 the iPhone 77AA0000 has the app open",
            "180 the iPhone 77AA0000 is gone: nothing was heard of it for 60 s",
        ])
    }

    @Test func whatIsOnThePhonesScreenIsSaid() {
        var evening = Evening()

        evening.at(100, Bench.iphone([Bench.session, Bench.otherSession], app: Self.iphone))
        evening.at(110, Self.tab("blocked", 110))
        evening.at(111, Self.tab("done", 111, session: Bench.otherSession))
        evening.at(112, Bench.iphone([Bench.session, Bench.otherSession], app: Self.iphone))
        #expect(Array(evening.said().dropFirst(2)) == [
            "110 tab 8F3A0C52 needs you",
            "110 tab 8F3A0C52 needs you, and phone 5C0D1E2F is not told for now: the iPhone 77AA0000 has it on its screen",
            "111 tab 9A1B0C52 finished",
            "111 tab 9A1B0C52 finished, and phone 5C0D1E2F is not told for now: the iPhone 77AA0000 has it on its screen",
            "112 tab 8F3A0C52 needs you, and phone 5C0D1E2F is not told: it was seen on the screen of the iPhone 77AA0000",
            "112 tab 9A1B0C52 finished, and phone 5C0D1E2F is not told: it was seen on the screen of the iPhone 77AA0000",
        ])

        // Left without an answer, and answered later: there is nothing more to say of it.
        evening.at(115, Bench.iphone(front: false, app: Self.iphone))
        evening.at(200, Self.tab("working", 200))
        #expect(evening.said() == ["115 the iPhone 77AA0000 has the app open no more"])

        // The same on another phone.
        evening.at(300, Bench.iphone([Bench.session], app: Self.iphone, kind: CatalogClient.android))
        evening.at(310, Self.tab("blocked", 310))
        evening.at(311, Bench.iphone([Bench.session], app: Self.iphone, kind: CatalogClient.android))
        #expect(evening.said() == [
            "300 the Android phone 77AA0000 has the app open",
            "310 tab 8F3A0C52 needs you",
            "310 tab 8F3A0C52 needs you, and phone 5C0D1E2F is not told for now: the Android phone 77AA0000 has it on its screen",
            "311 tab 8F3A0C52 needs you, and phone 5C0D1E2F is not told: it was seen on the screen of the Android phone 77AA0000",
        ])
    }

    /// The first half a minute, a message that is taken back, and one that cannot go.
    @Test func whatHappensToAMessageIsSaid() {
        var evening = Evening()

        evening.isDelivered = false
        evening.at(100, .woke)
        evening.at(101, Self.tab("blocked", 101))
        evening.at(135)
        #expect(Array(evening.said().dropFirst()) == [
            "100 this machine woke: no phone is told anything for half a minute, until it is known who is there",
            "101 tab 8F3A0C52 needs you",
            "130 tab 8F3A0C52 needs you: phone 5C0D1E2F is told now, 29 s after it began",
        ])

        evening.at(140, Bench.mac(Self.mac))
        evening.at(150, Bench.macGoes(Self.mac, idle: 5))
        evening.at(161)
        #expect(evening.said() == [
            "140 the Mac 9A0E1234 is in use, last input 0 s ago",
            "140 tab 8F3A0C52 needs you, and phone 5C0D1E2F is not told for now: the Mac 9A0E1234 is in use, last input 0 s ago",
            "140 tab 8F3A0C52 needs you: the message to phone 5C0D1E2F is taken back, as somebody is back",
            "150 the Mac 9A0E1234 quit Zutto",
            "150 tab 8F3A0C52 needs you: nobody is there any more, and phone 5C0D1E2F is told in 10 s, if nobody comes back",
            "160 tab 8F3A0C52 needs you: phone 5C0D1E2F is told now, 59 s after it began",
        ])

        evening.at(170, .answered(Bench.need(.blocked, 101), phone: Bench.phone, .unreachable))
        #expect(evening.said() == ["170 tab 8F3A0C52 needs you: the message to phone 5C0D1E2F did not go: the push server was not reached"])
        evening.at(180, .answered(nil, phone: Bench.phone, .sent))
        #expect(evening.said() == ["180 a test: the message to phone 5C0D1E2F is with the push server, which hands it to the phone"])
        evening.at(200, Self.tab("working", 200))
        #expect(evening.said() == [])
    }

    /// Something finished, is tried, and a question goes first; the session ends with the question
    /// under way.
    @Test func moreUrgentOneAndTheEndAreSaid() {
        var evening = Evening()

        evening.isDelivered = false
        evening.at(100, Self.tab("done", 100))
        evening.at(115, .reported(session: Bench.session, records: [Bench.record("", "done", ["working": 40, "done": 100]), Bench.record("task", "blocked", ["blocked": 115])]))
        evening.at(130)
        evening.at(140, .ended(session: Bench.session))
        #expect(Array(evening.said().dropFirst()) == [
            "100 tab 8F3A0C52 finished",
            "110 tab 8F3A0C52 finished: phone 5C0D1E2F is told now, 10 s after it began",
            "115 tab 8F3A0C52 (a task in it) needs you",
            "125 tab 8F3A0C52 finished: the message to phone 5C0D1E2F is taken back, as something more urgent goes first",
            "125 tab 8F3A0C52 (a task in it) needs you: phone 5C0D1E2F is told now, 10 s after it began",
            "140 tab 8F3A0C52 (a task in it) needs you: the message to phone 5C0D1E2F is taken back, as that is over",
            "140 tab 8F3A0C52 finished, and that is over: somebody answered, or it went on by itself",
        ])
    }

    /// The phone's own rules: dropped, held no longer than it says, and of two phones whose rules
    /// count an app.
    @Test func rulesOfAPhoneAreSaid() {
        let rules = CatalogPushRules(settle: 5, states: [
            "blocked": CatalogPushRules.State(longest: 60), "done": CatalogPushRules.State(whileActive: ["mac": .drop], seen: ["mac": .never]),
        ])
        var evening = Evening(rules: rules)

        #expect(evening.said() == [
            "1 phone 5C0D1E2F asks to be told when a tab needs you, failed or finished, by the usual rules but for what follows",
            "1 phone 5C0D1E2F has a rule of its own: a message waits 5 s after the last app that held it was left",
            #"1 phone 5C0D1E2F has a rule of its own: for "needs you": it is held for 60 s at most"#,
            #"1 phone 5C0D1E2F has a rule of its own: for "finished": it is never told when a Mac was in use as it happened"#,
            #"1 phone 5C0D1E2F has a rule of its own: for "finished": a Mac never shows that it was seen"#,
        ])
        evening.at(100, Bench.mac(Self.mac))
        evening.at(101, Self.tab("done", 101))
        evening.at(102, Self.tab("blocked", 102, session: Bench.otherSession))
        evening.at(105, Bench.mac(Self.mac, idle: 4))
        evening.at(150, Bench.mac(Self.mac))
        evening.at(163)
        #expect(Array(evening.said().dropFirst(3)) == [
            "102 tab 9A1B0C52 needs you",
            "102 tab 9A1B0C52 needs you, and phone 5C0D1E2F is not told for now: the Mac 9A0E1234 is in use, last input 2 s ago",
            "105 tab 8F3A0C52 finished, and phone 5C0D1E2F is never told, as its rules say: the Mac 9A0E1234 was in use when it happened",
            "162 tab 9A1B0C52 needs you: phone 5C0D1E2F is told now, 60 s after it began, though somebody is there, as its rules hold it for no longer",
            "164 tab 9A1B0C52 needs you: the message to phone 5C0D1E2F is with the push server, which hands it to the phone",
        ])

        evening.at(170, .subscribed(phone: Bench.otherPhone, states: ["done", "later"], rules: CatalogPushRules(apps: ["mac": CatalogPushRules.App(active: [])]), isReachedAnew: false))
        evening.at(171, Bench.mac(Self.otherMac, on: 9))
        #expect(evening.said().suffix(3) == [
            #"170 phone 5C0D1E2F asks to be told when a tab finished (not known here: "later"), by the usual rules but for what follows"#,
            "170 phone 5C0D1E2F has a rule of its own: a Mac never counts as in use",
            "171 the Mac 4B7C5678 is in use, last input 0 s ago, by the rules of phone 5C0D1E2F",
        ])
    }

    /// "Finished" is off at first, and somebody wants to know why it stayed quiet: each time once,
    /// and nothing of what stood before the phone came or before this agent.
    @Test func stateThatIsNotAskedForIsSaid() {
        var evening = Evening(states: ["blocked"])

        evening.at(100, Self.tab("done", 100))
        evening.at(110, Self.tab("done", 100))
        evening.at(120, Self.tab("working", 120))
        evening.at(130, Self.tab("done", 130))
        evening.at(135, Self.tab("done", 0, session: Bench.otherSession))
        #expect(Array(evening.said().dropFirst()) == [
            "100 tab 8F3A0C52 finished, and phone 5C0D1E2F does not ask to be told of that",
            "130 tab 8F3A0C52 finished, and phone 5C0D1E2F does not ask to be told of that",
        ])

        // One that was told already, or seen, says no more once the phone stops asking for it.
        evening = Evening(states: ["blocked", "done"])
        evening.at(100, Self.tab("done", 100))
        evening.at(120)
        _ = evening.said()
        evening.at(130, .subscribed(phone: Bench.phone, states: ["blocked"], isReachedAnew: false))
        #expect(evening.said() == ["130 phone 5C0D1E2F asks to be told when a tab needs you, by the usual rules"])
        // Asked again with the same it says nothing, as at each connection of the phone.
        evening.at(140, .subscribed(phone: Bench.phone, states: ["blocked"], isReachedAnew: false))
        #expect(evening.said() == [])
    }

    /// The Mac holds it, then the phone shows the tab, then the Mac is left: who holds it now is said.
    @Test func nextAppThatHoldsItIsNamed() {
        var evening = Evening(rules: CatalogPushRules(states: ["blocked": CatalogPushRules.State(seen: ["iphone": .never])]))

        evening.at(100, Bench.mac(Self.mac))
        evening.at(110, Self.tab("blocked", 110))
        evening.at(200, Bench.iphone([Bench.session], app: Self.iphone))
        _ = evening.said()
        evening.at(240, Bench.iphone([Bench.session], app: Self.iphone))
        #expect(evening.said() == [
            "220 the Mac 9A0E1234 is not in use any more: no input for 120 s",
            "240 tab 8F3A0C52 needs you, and phone 5C0D1E2F is not told for now: the iPhone 77AA0000 has it on its screen",
        ])
    }

    /// One of two connections ends: that is the reason, however long the other one was silent.
    @Test func endOfOneOfTwoConnectionsIsTheReason() {
        var evening = Evening(rules: CatalogPushRules(apps: ["mac": CatalogPushRules.App(active: [[:]])]))

        evening.at(100, Bench.mac(Self.mac, on: 1))
        evening.at(200, Bench.mac(Self.mac, on: 2))
        evening.at(300, Bench.mac(Self.mac, on: 2))
        evening.at(310, .hungUp(connection: 2))
        _ = evening.said()
        evening.at(500)
        #expect(evening.said() == ["330 the Mac 9A0E1234 is gone: its connection ended 20 s before"])

        // With both there and silent it is the silence, since the last word on either.
        evening.at(600, Bench.mac(Self.mac, on: 3))
        _ = evening.said()
        evening.at(900)
        #expect(evening.said() == ["750 the Mac 9A0E1234 is gone: nothing was heard of it for 150 s"])
    }

    /// What is not as usual is said word by word, and what is not known here is named; the usual rules
    /// written out are the usual rules.
    @Test func rulesAreSaidInSentencesThatFit() {
        let rules = CatalogPushRules(
            apps: [
                "mac": CatalogPushRules.App(active: [["idle": .within(60), "front": .isSo(true)]], silent: 70, gone: 9_000),
                "watch": CatalogPushRules.App(active: [[:]]),
            ],
            states: ["later": CatalogPushRules.State(wait: 5), "error": CatalogPushRules.State(wait: 0, active: ["iphone": []], seen: ["iphone": .never])]
        )

        #expect(CatalogPushRules.usual.unusual == [])
        #expect(CatalogPushRules().unusual == [])
        #expect(rules.unusual == [
            #"a Mac counts as in use when it says one of [{"front":true,"idle":60}]"#,
            "a Mac counts as gone 70 s after its last word",
            "a Mac counts as gone 600 s after its connection ended",
            #"an app of the kind "watch" counts as in use when it says one of [{}]"#,
            #"for "failed": it has to last 0 s"#,
            #"for "failed": an iPhone never counts as in use"#,
            #"for "failed": an iPhone never shows that it was seen"#,
            #"it has a rule for "later", which is not known here"#,
        ])

        var state = CatalogPushRules.State()

        state.whileActive = ["mac": "wait for\nKim"]
        #expect(CatalogPushRules(states: ["done": state]).unusual == [#"for "finished": "waitforKim" about a Mac is not known here, so that is as usual"#])
    }

    /// Rules that are too long count as none, and it says so, once.
    @Test func rulesThatAreTooLongAreSaidToBe() {
        let names = (0..<300).map { "app\($0)" }
        let rules = CatalogPushRules(apps: Dictionary(uniqueKeysWithValues: names.map { ($0, CatalogPushRules.App(silent: 40)) }))
        var evening = Evening(rules: rules)

        #expect(!rules.fits)
        #expect(evening.said() == [
            "1 phone 5C0D1E2F asks to be told when a tab needs you, failed or finished, by the usual rules, as its own are too long",
        ])
        evening.at(5, .subscribed(phone: Bench.phone, states: ["blocked", "error", "done"], rules: rules, isReachedAnew: false))
        #expect(evening.said() == [])
        evening.at(6, .subscribed(phone: Bench.phone, states: ["blocked", "error", "done"], isReachedAnew: false))
        #expect(evening.said() == ["6 phone 5C0D1E2F asks to be told when a tab needs you, failed or finished, by the usual rules"])
    }

    /// Whatever an app or a phone calls things, only what belongs there is written, on one line.
    @Test func noWordOfOthersIsWrittenAsItIs() {
        let rules = CatalogPushRules(apps: ["m\nac \u{1B}[31m Kim's": CatalogPushRules.App(silent: 40)])
        let asked = PushNews(at: 0, what: .asked(phone: "P", states: ["blocked", "Kim's\n"], rules: rules, areTooLong: false)).lines(phoneCount: 1)
        let there = PushNews(at: 0, what: .isThere(PushNews.Who(app: "1234567890", kind: "Kim's\n"), phones: ["P"])).lines(phoneCount: 1)

        #expect(asked == [
            #"phone P asks to be told when a tab needs you (not known here: "Kims"), by the usual rules but for what follows"#,
            #"phone P has a rule of its own: an app of the kind "mac31mKims" counts as gone 40 s after its last word"#,
        ])
        #expect(there == ["the app 12345678 is in use"])
    }
}
