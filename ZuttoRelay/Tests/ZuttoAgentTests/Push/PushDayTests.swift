//
//  PushDayTests.swift
//  ZuttoAgentTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// When a phone is told, by what a person does: at a Mac, with the app on an iPhone in hand, or
/// away. Each is one tab that finishes or asks at second 0, the words the apps say around it, and
/// the second at which the phone hears of it, by the usual rules.
struct PushDayTests {
    private typealias Bench = PushDeciderBench
    private typealias Step = (Double, PushHappening)

    private static let tab = Bench.session
    private static let otherTab = Bench.otherSession

    /// Plays it, and says when the message is first sent, or `nil`.
    private static func told(_ state: String, _ steps: [Step] = [], until end: Double = 1_000, rules: CatalogPushRules? = nil) -> Double? {
        messages(state, steps, until: end, rules: rules).first
    }

    /// The same with each time it is sent, as one can be withdrawn and sent again.
    private static func messages(_ state: String, _ steps: [Step], until end: Double = 1_000, rules: CatalogPushRules? = nil) -> [Double] {
        let zero = 10_000.0
        var bench = Bench(wanting: ["blocked", "error", "done"], delay: nil)
        var sent: [Double] = []

        if let rules {
            _ = bench.take(1, .subscribed(phone: Bench.phone, states: ["blocked", "error", "done"], rules: rules, isReachedAnew: false))
        }

        let begins: Step = (0, .reported(session: tab, records: [Bench.record("", state, ["working": zero - 30, state: zero])]))
        let ends: Step = (end, .timePassed)

        for (second, happening) in (steps + [begins, ends]).sorted(by: { $0.0 < $1.0 }) {
            // Whatever is due before it.
            for _ in 0..<100 {
                guard let next = bench.next, next < zero + second else {
                    break
                }

                note(bench.pass(next), at: next)
            }

            note(bench.take(zero + second, happening), at: zero + second)
        }

        func note(_ orders: [PushOrder], at moment: Double) {
            for case .send in orders {
                sent.append(((moment - zero) * 1_000).rounded() / 1_000)
            }
        }

        return sent
    }

    /// A word every so often, as an app that goes on says it.
    private static func every(_ step: Double, from: Double, to: Double, _ word: (Double) -> PushHappening) -> [Step] {
        stride(from: from, through: to, by: step).map { ($0, word($0)) }
    }

    // MARK: With the app on the iPhone

    /// It finishes on the screen, and the app says so at once; then it is left.
    @Test func whatFinishedOnThePhonesScreenIsQuiet() {
        let steps: [Step] = [(-20, Bench.iphone([Self.tab])), (0.2, Bench.iphone([Self.tab]))]

        #expect(Self.told("done", steps + [(3, Bench.iphone(front: false))]) == nil)
        // Without a last word, too: its connection ends, or nothing comes any more.
        #expect(Self.told("done", steps + [(3, .hungUp(connection: 2))]) == nil)
        #expect(Self.told("done", steps) == nil)
    }

    /// The phone lost its network before it finished: the app never saw it.
    @Test func whatFinishedWhileThePhoneWasLostIsTold() {
        // A minute after its last word it does not count any more, and then the ten seconds.
        #expect(Self.told("done", [(-20, Bench.iphone([Self.tab]))]) == 50)
        #expect(Self.told("done", [(-20, Bench.iphone([Self.tab])), (-1, .hungUp(connection: 2))]) == 29)
    }

    @Test(arguments: ["done", "blocked", "error"])
    func anotherTabThanTheOneOnTheScreenIsTold(state: String) {
        #expect(Self.told(state, Self.every(20, from: -20, to: 900) { _ in Bench.iphone([Self.otherTab]) }) == 10)
        #expect(Self.told(state, Self.every(20, from: -20, to: 900) { _ in Bench.iphone() }) == 10)
    }

    /// Whoever looked at a question on a phone and leaves it without an answer knows of it, however
    /// they leave: to the list, out of the app, or with the phone lost or the app killed.
    @Test(arguments: ["blocked", "error"], [CatalogClient.iphone, CatalogClient.android])
    func questionThatWasOnThePhonesScreenIsQuiet(state: String, kind: String) {
        let looks = Bench.iphone([Self.tab], kind: kind)
        let steps: [Step] = [(-20, looks), (0.2, looks)]

        #expect(Self.told(state, steps + [(3, Bench.iphone(front: false, kind: kind))]) == nil)
        #expect(Self.told(state, steps + [(20, looks), (30, Bench.iphone(front: false, kind: kind))]) == nil)
        #expect(Self.told(state, steps + Self.every(20, from: 30, to: 900) { _ in Bench.iphone(kind: kind) }) == nil)
        #expect(Self.told(state, steps + [(5, .hungUp(connection: 2))]) == nil)
        #expect(Self.told(state, steps) == nil)
        // Opened later, on its way to the phone or held: it is seen then, and taken back.
        #expect(Self.messages(state, [(5, looks), (20, Bench.iphone(front: false, kind: kind))]) == [])
        #expect(Self.messages(state, [(12, looks), (20, Bench.iphone(front: false, kind: kind))]) == [10])
    }

    /// The app had it on its screen and never heard of it, as the phone lost its network before.
    @Test(arguments: ["blocked", "error"])
    func questionThatThePhoneNeverHeardOfIsTold(state: String) {
        #expect(Self.told(state, [(-20, Bench.iphone([Self.tab]))]) == 50)
        #expect(Self.told(state, [(-20, Bench.iphone([Self.tab])), (-1, .hungUp(connection: 2))]) == 29)
    }

    /// At a Mac only an answer ends a question: whoever saw it there and leaves is told.
    @Test(arguments: ["blocked", "error"])
    func questionThatWasSeenAtTheMacIsTold(state: String) {
        let there = Self.every(20, from: -20, to: 40) { _ in Bench.mac(front: true, visible: [Self.tab]) }

        #expect(Self.told(state, there + [(50, Bench.macGoes())]) == 60)
        // Looked at on the phone as well, it is quiet.
        #expect(Self.told(state, there + [(30, Bench.iphone([Self.tab])), (35, Bench.iphone(front: false)), (50, Bench.macGoes())]) == nil)
    }

    /// The question was seen, and the program asks another one: after an answer, however short it
    /// worked between the two, that is a new one. The same one reported again is not.
    @Test func nextQuestionIsNewAndTheSameOneIsNot() {
        var bench = Bench(wanting: ["blocked"])

        _ = bench.take(99, Bench.iphone([Self.tab]))
        _ = bench.hear(100, "blocked", ["working": 90, "blocked": 100])
        _ = bench.take(100.2, Bench.iphone([Self.tab]))
        _ = bench.take(103, Bench.iphone(front: false))
        #expect(bench.hear(110, "blocked", ["working": 90, "blocked": 100]) == [])
        #expect(bench.pass(200) == [])
        #expect(bench.hear(300.1, "blocked", ["working": 300, "blocked": 300.046]) == [])
        #expect(bench.pass(310.1) == [Bench.send(.blocked, 300.046)])
    }

    /// A question is looked at on the phone, and another one waits behind it, unseen. The first is
    /// answered at the Mac, the second takes its place there with no work between, and the Mac is
    /// left. A holder that says that `blocked` began anew has the phone told of it; one from before
    /// says the first one's moment for both, and it stays quiet, as it did.
    @Test(arguments: [true, false])
    func questionThatWaitedBehindAnotherIsToldOnItsOwn(isNewHolder: Bool) {
        var bench = Bench(wanting: ["blocked"])
        let second = isNewHolder ? 172.111 : 123.994

        _ = bench.take(120, Bench.iphone([Self.tab]))
        _ = bench.hear(123.994, "blocked", ["working": 122, "blocked": 123.994])
        _ = bench.take(124.2, Bench.iphone([Self.tab]))
        _ = bench.take(130, Bench.iphone(front: false))
        _ = bench.take(165, Bench.mac())
        #expect(bench.hear(172.111, "blocked", ["working": 122, "blocked": second]) == [])
        _ = bench.take(175, Bench.mac())
        _ = bench.take(180, Bench.macGoes(idle: 1))
        #expect(bench.pass(190) == (isNewHolder ? [Bench.send(.blocked, 172.111)] : []))
        #expect(bench.pass(900) == [])
    }

    /// A question is seen on the phone, which is put away, and answered at the Mac eight seconds after
    /// it came: the next one comes at once, and the Mac is left four seconds later. And a countdown,
    /// with nobody there: told once, ten seconds after the last of its steps that was new.
    @Test func quickQuestionBehindOneThatWasSeenIsTold() {
        var bench = Bench(wanting: ["blocked"])
        var questions = ProgramQuestions()
        var began = 0.0

        /// The program asks this, at a second: what is ordered, with the moment the session says.
        func ask(_ message: String, _ second: Double) -> [PushOrder] {
            let report = ProgramQuestions.Report(id: "", isBlocked: true, kind: "permission", message: message)

            if questions.take([report], at: Bench.at(second)) == [""] || began == 0 {
                began = second
            }

            return bench.hear(second, "blocked", ["working": 90, "blocked": began])
        }

        _ = bench.take(99, Bench.iphone([Self.tab]))
        #expect(ask("one", 100) == [])
        _ = bench.take(100.2, Bench.iphone([Self.tab]))
        _ = bench.take(103, Bench.iphone(front: false))
        _ = bench.take(106, Bench.mac())
        #expect(ask("two", 108) == [])
        _ = bench.take(112, Bench.macGoes())
        #expect(bench.pass(122) == [Bench.send(.blocked, 108)])
        _ = bench.take(123, Bench.sent(.blocked, 108))

        _ = bench.hear(200, "working", ["working": 200, "blocked": 108])
        _ = questions.take([], at: Bench.at(200))

        var orders: [(Double, PushOrder)] = []

        for step in 0..<300 {
            let second = 300.0 + Double(step)

            if step == 0 {
                began = 0
            }

            orders += (ask("Goes on in \(300 - step) s", second) + bench.pass(second + 0.5)).map { (second, $0) }

            for case .send(let need, let phone) in orders.last.map({ [$0.1] }) ?? [] where orders.last?.0 == second {
                _ = bench.take(second + 0.6, .answered(need, phone: phone, .sent))
            }
        }

        #expect(orders.map(\.1) == [Bench.send(.blocked, 303)])
        #expect(orders.first?.0 == 313)
    }

    /// A phone whose rules say that nothing on a screen counts as seen: it is held while the tab is
    /// there, and told ten seconds after it was left, but for a moment in the Control Centre.
    @Test func questionThatIsLeftIsToldByARule() {
        let rules = Self.rules(seen: ["iphone": .never])
        let steps: [Step] = [(-20, Bench.iphone([Self.tab])), (0.2, Bench.iphone([Self.tab]))]
        let left = steps + [(20, Bench.iphone([Self.tab])), (30, Bench.iphone(front: false))]

        #expect(Self.told("blocked", left, rules: rules) == 40)
        #expect(Self.told("blocked", left + Self.every(20, from: 35, to: 900) { _ in Bench.iphone([Self.tab]) }, until: 900, rules: rules) == nil)
        #expect(Self.told("blocked", left + Self.every(20, from: 41, to: 900) { _ in Bench.iphone([Self.tab]) }, until: 900, rules: rules) == 40)
        #expect(Self.told("blocked", steps + [(5, .hungUp(connection: 2))], rules: rules) == 35)
        #expect(Self.told("blocked", steps + [(20, Bench.iphone([Self.tab]))], rules: rules) == 90)
    }

    /// The network stands still as the app says that the tab is on its screen, and the person
    /// leaves; the tab finishes; and only then does the word arrive.
    @Test func wordThatArrivesLateShowsOnlyWhatTheAppHadHeard() {
        func late(_ state: String, records: [CatalogProgramStatus]? = nil, _ word: (PushHeard) -> PushHappening) -> [PushOrder] {
            var bench = Bench(wanting: ["blocked", "error", "done"], delay: nil)
            let working = Bench.record("", "working", ["working": 90])

            _ = bench.take(90, .reported(session: Self.tab, records: [working]))

            let before = bench.decider.reports

            _ = bench.take(100, .reported(session: Self.tab, records: records ?? [Bench.record("", state, ["working": 90, state: 100])]))
            // It arrives, five seconds later, as if it had been said just now.
            _ = bench.take(105, word(PushHeard(now: before, input: before)))
            // The next one, which has heard of it, and says that nobody is there any more.
            _ = bench.take(106, .hungUp(connection: 1))

            return bench.pass(1_000)
        }

        let phone = CatalogClient(facts: [CatalogClient.front: .flag(true)], visible: [Self.tab])
        let mac = CatalogClient(facts: [CatalogClient.idle: .secondsAgo(0)])

        #expect(late("done") { .said(phone, app: "i", kind: "iphone", heard: $0, connection: 1) } == [Bench.send(.done, 100)])
        #expect(late("done") { .said(mac, app: "a", kind: "mac", heard: $0, connection: 1) } == [Bench.send(.done, 100)])
        // One that had heard of it as the last input was made, or as it said what is on the screen.
        #expect(late("done") { .said(phone, app: "i", kind: "iphone", heard: PushHeard(now: ($0.now ?? 0) + 1), connection: 1) } == [])
        #expect(late("done") { .said(mac, app: "a", kind: "mac", heard: PushHeard(input: ($0.input ?? 0) + 1), connection: 1) } == [])
        // It had heard of it by the time it spoke, and the input was from before.
        #expect(late("done") { .said(mac, app: "a", kind: "mac", heard: PushHeard(now: ($0.now ?? 0) + 1, input: $0.input), connection: 1) } == [Bench.send(.done, 100)])
        // One that does not say what it had heard, as it had no mark of this agent.
        #expect(late("done") { _ in .said(phone, app: "i", kind: "iphone", heard: PushHeard(now: 0, input: 0), connection: 1) } == [Bench.send(.done, 100)])
    }

    /// A tab that finishes, works and finishes anew is another need, which an app has to hear of
    /// anew; and so is the question of a task beside the program's own record.
    @Test func eachBeginningHasToBeHeardOf() {
        let seen = CatalogPushRules(states: [
            "blocked": CatalogPushRules.State(wait: 0, seen: ["iphone": .visible]), "done": CatalogPushRules.State(wait: 0),
        ])
        var bench = Bench(wanting: [])

        _ = bench.take(1, .subscribed(phone: Bench.phone, states: ["blocked", "done"], rules: seen, isReachedAnew: false))

        func word(_ number: Int, front: Bool = true) -> PushHappening {
            .said(CatalogClient(facts: [CatalogClient.front: .flag(front)], visible: [Self.tab]), app: "i", kind: "iphone", heard: PushHeard(now: number), connection: 1)
        }

        #expect(bench.take(99, word(0)) == [])
        #expect(bench.hear(100, "done", ["working": 90, "done": 100]) == [])
        #expect(bench.take(101, word(1)) == [])
        #expect(!bench.decider.phones[0].told.isEmpty)
        #expect(bench.hear(110, "working", ["working": 110, "done": 100]) == [])
        #expect(bench.hear(120, "done", ["working": 110, "done": 120]) == [])
        // The word that had heard of the first one alone.
        #expect(bench.take(121, word(2, front: false)) == [])
        #expect(bench.pass(131) == [Bench.send(.done, 120)])
        #expect(bench.take(131, Bench.sent(.done, 120)) == [])

        let records = [Bench.record("", "working", ["working": 140]), Bench.record("task", "blocked", ["blocked": 200])]

        #expect(bench.take(200, .reported(session: Self.tab, records: records)) == [Bench.send(.blocked, 200, record: "task")])
        #expect(bench.take(201, word(3)) == [Bench.withdraw(.blocked, 200, record: "task")])
        #expect(bench.decider.phones[0].told[Self.tab]?["task"] == nil)
        #expect(bench.take(202, word(4)) == [])
        #expect(bench.decider.phones[0].told[Self.tab]?["task"] == ["blocked": Bench.at(200)])
    }

    // MARK: At a Mac

    @Test func whatFinishedBeforeAnInputAtTheMacIsQuiet() {
        #expect(Self.told("done", [(-20, Bench.mac()), (5, Bench.mac())]) == nil)
        // By key or mouse: quitting is an input.
        #expect(Self.told("done", [(-20, Bench.mac()), (4, Bench.macGoes())]) == nil)
        #expect(Self.told("done", [(-20, Bench.mac()), (4, Bench.macGoes(idle: 1))]) == nil)
        // It is the input that counts, and not the word: this one is from before.
        #expect(Self.told("done", [(-20, Bench.mac()), (4, Bench.macGoes(idle: 5))]) == 14)
    }

    /// It begins the moment the person gets up, or a while after: two minutes after the last
    /// input nobody is there, and ten seconds later the phone is told.
    @Test func whoWalksAwayFromTheMacIsTold() {
        #expect(Self.told("done", [(-1, Bench.mac())]) == 129)
        #expect(Self.told("done", [(-60, Bench.mac()), (0, Bench.mac(idle: 60))]) == 70)
        #expect(Self.told("done", [(-240, Bench.mac(idle: 60)), (-180, Bench.mac(idle: 120))]) == 10)
        #expect(Self.told("done", [(-300, Bench.mac()), (0, Bench.mac(idle: 300))]) == 10)
    }

    @Test func whoWorksOnIsToldOnceTheyLeft() {
        // In the browser: Zutto is not in front.
        let works = Self.every(20, from: -20, to: 200) { _ in Bench.mac(front: false) }

        #expect(Self.told("blocked", works, until: 329) == nil)
        #expect(Self.told("blocked", works) == 330)
        #expect(Self.told("done", works) == nil)
    }

    @Test func questionIsToldTenSecondsAfterTheAppIsQuit() {
        #expect(Self.told("blocked", [(-20, Bench.mac()), (4, Bench.macGoes())]) == 14)
        #expect(Self.told("blocked", Self.every(20, from: -20, to: 180) { _ in Bench.mac() } + [(200, Bench.macGoes())]) == 210)
    }

    @Test func questionIsToldHalfAMinuteAfterACrash() {
        #expect(Self.told("blocked", [(-20, Bench.mac()), (45, Bench.mac()), (50, .hungUp(connection: 1))]) == 80)
    }

    /// A lid that is closed is not opened again in a moment.
    @Test func closedLidTellsAtOnce() {
        let steps: [Step] = [(-20, Bench.mac()), (45, Bench.mac())]

        #expect(Self.told("blocked", steps + [(50, Bench.macGoes(idle: 5, CatalogClient.sleep))]) == 50)
        // Its last word is lost, and so is its connection, of which nobody hears.
        #expect(Self.told("blocked", steps) == 175)
    }

    /// It is the last one that counts: another Mac was left two minutes and a moment before.
    @Test func lidThatIsClosedLastTellsAtOnce() {
        let other: [Step] = [(-75, Bench.mac("b", on: 3)), (-20, Bench.mac())]

        #expect(Self.told("blocked", other + [(50, Bench.macGoes(idle: 5, CatalogClient.sleep))]) == 50)
        // The other way round somebody may be back at the one that is awake.
        #expect(Self.told("blocked", [(-20, Bench.mac("b", on: 3)), (-20, Bench.mac()), (49, Bench.macGoes("a", CatalogClient.sleep)), (50, Bench.macGoes("b", on: 3))]) == 60)
        // One that held nothing any more takes nothing from the wait after the last one.
        #expect(Self.told("blocked", [(-300, Bench.mac("b", on: 3)), (-20, Bench.mac()), (50, Bench.macGoes()), (55, Bench.macGoes("b", idle: 355, CatalogClient.sleep, on: 3))]) == 60)
    }

    /// The tab is on the Mac that sleeps: it is tried as it falls asleep, and what did not leave
    /// has another chance half a minute after it wakes.
    @Test func closedLidOfTheMacTheTabIsOnTellsAtOnceAndAfterTheWake() {
        let steps: [Step] = [(-20, Bench.mac()), (45, Bench.mac()), (50, Bench.macGoes(idle: 5, CatalogClient.sleep)), (500, .woke)]

        #expect(Self.messages("blocked", steps) == [50, 530])
        #expect(Self.messages("blocked", steps + Self.every(20, from: 510, to: 1_000) { _ in Bench.mac() }) == [50])
    }

    // MARK: Nobody, and more than one

    @Test func withoutAnAppItIsToldAtOnce() {
        #expect(Self.told("blocked") == 10)
        #expect(Self.told("done") == 10)
    }

    @Test func oneOfTwoMacsInUseIsEnough() {
        let steps = Self.every(20, from: -20, to: 900) { _ in Bench.mac("b", on: 3) } + [(-20, Bench.mac("a")), (30, Bench.macGoes("a"))]

        #expect(Self.told("blocked", steps, until: 900) == nil)
    }

    /// Who leaves the Mac and takes the phone is not told of another tab until the Mac is out.
    @Test func macThatWasJustLeftHoldsWhatThePhoneWouldSend() {
        let steps = [(-20, Bench.mac())] + Self.every(20, from: -10, to: 900) { _ in Bench.iphone([Self.otherTab]) }

        #expect(Self.told("blocked", steps) == 110)
    }

    /// The network drops for ten seconds, and the app is back on another connection.
    @Test func networkThatDropsForAMomentTellsNothing() {
        let after = Self.every(20, from: 30, to: 900) { _ in Bench.mac(on: 3) }

        #expect(Self.told("blocked", [(-20, Bench.mac()), (20, .hungUp(connection: 1))] + after, until: 900) == nil)
        // Its old connection hangs, and ends much later.
        #expect(Self.told("blocked", [(-20, Bench.mac()), (300, .hungUp(connection: 1))] + after, until: 900) == nil)
    }

    /// An old connection to the phone hangs, and says that the tab is still on its screen.
    @Test func deadConnectionDoesNotSayThatSomebodyLooks() {
        let steps: [Step] = [(-20, Bench.iphone([Self.tab], on: 1)), (-10, Bench.iphone(front: false, on: 2)), (5, Bench.iphone([Self.tab], on: 1))]

        #expect(Self.told("done", steps) == 10)
    }

    @Test func beginsWhileTheyAreThereAndIsDueOnceTheyLeft() {
        // Due when they are gone already: the ten seconds after they left count.
        #expect(Self.told("done", [(-115, Bench.mac())]) == 15)
        #expect(Self.told("blocked", [(-20, Bench.mac()), (2, Bench.macGoes())]) == 12)
        // They left just before.
        #expect(Self.told("blocked", [(-20, Bench.mac()), (-1, Bench.macGoes())]) == 10)
    }

    @Test func beginsWhileNobodyIsThereAndIsDueWhenTheyAre() {
        let back = Self.every(20, from: 5, to: 900) { _ in Bench.mac() }

        #expect(Self.told("done", back) == nil)
        #expect(Self.told("blocked", back, until: 900) == nil)
        #expect(Self.told("blocked", [(5, Bench.mac())]) == 135)
    }

    // MARK: Other rules

    private static func rules(mac: CatalogPushRules.Act? = nil, iphone: CatalogPushRules.Act? = nil, active: [CatalogPushRules.App.Entry]? = nil, seen: [String: CatalogPushRules.Seen]? = nil) -> CatalogPushRules {
        var acts: [String: CatalogPushRules.Act] = [:]

        acts["mac"] = mac
        acts["iphone"] = iphone

        return CatalogPushRules(
            apps: ["mac": CatalogPushRules.App(active: active)],
            states: ["blocked": CatalogPushRules.State(whileActive: acts, seen: seen), "done": CatalogPushRules.State(whileActive: acts, seen: seen)]
        )
    }

    /// `drop` is done with once the app says that it had heard of it, long before it is due, and
    /// they can leave a moment later. An app that goes says so, too.
    @Test func droppedIsNeverTold() {
        let rules = Self.rules(mac: .drop)
        let there: [Step] = [(-1, Bench.mac()), (5, Bench.mac(idle: 6))]

        #expect(Self.told("done", there, rules: rules) == nil)
        #expect(Self.told("done", there + [(11, Bench.macGoes(idle: 12))], rules: rules) == nil)
        #expect(Self.told("done", there + [(5.1, Bench.macGoes(idle: 6))], rules: rules) == nil)
        #expect(Self.told("done", [(-1, Bench.mac()), (0.5, Bench.macGoes(idle: 1))], rules: rules) == nil)
        #expect(Self.told("done", [(-1, Bench.mac()), (0.5, Bench.macGoes(idle: 1, CatalogClient.sleep))], rules: rules) == nil)
        // They had left before it happened, by the goodbye or by the time.
        #expect(Self.told("done", [(-1, Bench.macGoes()), (0.5, .hungUp(connection: 1))], rules: rules) == 10)
        #expect(Self.told("done", [(-1, Bench.mac(idle: 119)), (5, Bench.mac(idle: 125))], rules: rules) == 10)
        // It says so late, and is then done with at once.
        #expect(Self.told("done", [(-1, Bench.mac()), (60, Bench.mac(idle: 61))], rules: rules) == nil)
        // It never does: held for as long as somebody is there, as by `hold`.
        #expect(Self.told("done", [(-1, Bench.mac())], rules: rules) == 129)
        // While it is tried they come back.
        #expect(Self.messages("done", [(15, Bench.mac(idle: 30)), (100, Bench.macGoes(idle: 115))], rules: rules) == [10])
    }

    /// "Never" for what finishes while the app is open, in another tab than the one on its screen: the
    /// person leaves five seconds later, and hears nothing, as in a chat they had open.
    @Test func whatFinishesWhileTheAppIsOpenIsNeverToldByDrop() {
        let rules = Self.rules(iphone: .drop)
        let open: [Step] = [(-20, Bench.iphone([Self.otherTab])), (0.2, Bench.iphone([Self.otherTab]))]

        for goes in [Bench.iphone(front: false), .hungUp(connection: 2)] {
            #expect(Self.told("done", open + [(5, goes)], rules: rules) == nil)
        }

        // The app never heard of it, and its connection is lost.
        #expect(Self.told("done", [open[0], (5, .hungUp(connection: 2))], rules: rules) == 35)
        // Before it happened they had left.
        #expect(Self.told("done", [open[0], (-5, Bench.iphone(front: false)), (5, Bench.iphone(front: false))], rules: rules) == 10)
    }

    /// What was dropped stays so over a restart of the agent, and the same state that begins anew is
    /// told.
    @Test func droppedStaysSoAndTheNextIsNew() {
        var bench = Bench(wanting: [])

        _ = bench.take(1, .subscribed(phone: Bench.phone, states: ["done"], rules: Self.rules(mac: .drop), isReachedAnew: false))
        _ = bench.take(99, Bench.mac())
        _ = bench.hear(100, "done", ["done": 100])
        _ = bench.take(101, Bench.mac(idle: 2))
        #expect(bench.next == nil)
        _ = bench.take(102, Bench.macGoes(idle: 3))
        bench.startAgain(103)
        #expect(bench.hear(104, "done", ["done": 100]) == [])
        #expect(bench.pass(200) == [])
        #expect(bench.hear(300, "done", ["working": 250, "done": 300]) == [])
        #expect(bench.pass(310) == [Bench.send(.done, 300)])
    }

    /// The app is in front and says so, the agent's machine sleeps, and the person leaves. After the
    /// wake that word arrives, from before the question was heard of: it counts from then on, as
    /// nobody knows its age, and must not have the question dropped that nobody heard of.
    @Test(arguments: [CatalogPushRules.Act.drop, .hold])
    func wordThatWaitedThroughASleepDropsNothing(act: CatalogPushRules.Act) {
        let word = PushHappening.said(
            CatalogClient(facts: [CatalogClient.front: .flag(true)]), app: "i", kind: CatalogClient.iphone, heard: PushHeard(now: 0), connection: 2
        )

        // Over a connection that is there still, and over one that ends a moment later.
        #expect(Self.told("blocked", [(1, .woke), (1, word)], rules: Self.rules(iphone: act)) == 71)
        #expect(Self.told("blocked", [(1, .woke), (1, word), (2, .hungUp(connection: 2))], rules: Self.rules(iphone: act)) == 32)
    }

    /// `drop` before `hold` before `send`.
    @Test func strongestOfSeveralAppsCounts() {
        let there = [(-1.0, Bench.mac(idle: 5)), (-1.0, Bench.iphone())]

        #expect(Self.told("blocked", there, rules: Self.rules(mac: .send, iphone: .send)) == 10)
        #expect(Self.told("blocked", there, rules: Self.rules(mac: .hold, iphone: .send)) == 124)
        #expect(Self.told("blocked", there, rules: Self.rules(mac: .send, iphone: .hold)) == 69)
        #expect(Self.told("blocked", there + [(5, Bench.iphone())], rules: Self.rules(mac: .hold, iphone: .drop)) == nil)
    }

    /// With Zutto in front alone: typing elsewhere holds nothing, and nothing counts as seen by it.
    @Test func macCountsOnlyWithZuttoInFrontByARule() {
        let rules = Self.rules(active: [["idle": .within(120), "front": .isSo(true)]])

        #expect(Self.told("done", [(-1, Bench.mac(front: false)), (5, Bench.mac(front: false))], rules: rules) == 10)
        #expect(Self.told("done", [(-1, Bench.mac(front: true)), (5, Bench.mac(front: true))], rules: rules) == nil)
        // One that does not say the fact is not in front.
        #expect(Self.told("done", [(-1, Bench.mac()), (5, Bench.mac())], rules: rules) == 10)
    }

    /// An entry without a condition: the app counts for as long as it is connected and speaks.
    @Test func connectedIsEnoughByARule() {
        let rules = Self.rules(active: [[:]])

        #expect(Self.told("blocked", Self.every(60, from: -20, to: 400) { Bench.mac(idle: Int($0) + 4_000) }, until: 540, rules: rules) == nil)
        #expect(Self.told("blocked", [(-20, Bench.mac(idle: 4_000)), (50, .hungUp(connection: 1))], rules: rules) == 80)
        // Its silence, and what it goes with, count all the same.
        #expect(Self.told("blocked", [(-20, Bench.mac(idle: 4_000))], rules: rules) == 140)
        #expect(Self.told("blocked", [(-20, Bench.mac(idle: 4_000)), (50, Bench.macGoes(idle: 4_070))], rules: rules) == 60)
        // No entry at all: a Mac never counts.
        #expect(Self.told("blocked", [(-20, Bench.mac())], rules: Self.rules(active: [])) == 10)
    }

    /// A fact and a kind this agent never heard of.
    @Test func rulesAreOnWhateverAnAppSays() {
        let calls = CatalogClient(facts: ["call": .flag(true), "idle": .secondsAgo(900)])
        let pad = CatalogClient(facts: ["touched": .secondsAgo(10)], visible: [Self.tab])
        let rules = CatalogPushRules(
            apps: [
                "mac": CatalogPushRules.App(active: [["idle": .within(120)], ["call": .isSo(true)]]),
                "ipad": CatalogPushRules.App(active: [["touched": .within(60)]]),
            ],
            states: ["blocked": CatalogPushRules.State(whileActive: ["ipad": .holdVisible]), "done": CatalogPushRules.State(whileActive: ["ipad": .hold], seen: ["ipad": .visible])]
        )

        #expect(Self.told("blocked", [(-1, .said(calls, app: "a", kind: "mac", connection: 1))], rules: rules) == 159)
        #expect(Self.told("blocked", [(-1, .said(pad, app: "p", kind: "ipad", connection: 1))], rules: rules) == 59)
        #expect(Self.told("done", [(1, .said(pad, app: "p", kind: "ipad", connection: 1))], rules: rules) == nil)
        // Without a rule for it such an app counts for nothing.
        #expect(Self.told("blocked", [(-1, .said(pad, app: "p", kind: "ipad", connection: 1))]) == 10)
    }

    // MARK: What a state says by itself

    /// A question rings while the person is in the browser; what finished stays quiet.
    @Test func stateCountsAppsByItsOwnConditions() {
        let rules = CatalogPushRules(states: ["blocked": CatalogPushRules.State(active: ["mac": [["idle": .within(120), "front": .isSo(true)]]])])
        let inTheBrowser = Self.every(20, from: -20, to: 400) { _ in Bench.mac(front: false) }
        let inZutto = Self.every(20, from: -20, to: 400) { _ in Bench.mac(front: true) }

        #expect(Self.told("blocked", inTheBrowser, rules: rules) == 10)
        #expect(Self.told("done", inTheBrowser, rules: rules) == nil)
        #expect(Self.told("blocked", inZutto, until: 500, rules: rules) == nil)
        // Zutto goes behind another window, and it is told ten seconds later.
        #expect(Self.told("blocked", [(-20, Bench.mac(front: true)), (45, Bench.mac(front: false))], rules: rules) == 55)
        #expect(Self.told("error", inTheBrowser, until: 500, rules: rules) == nil)
    }

    /// What says that something was seen goes by the same conditions.
    @Test func seenGoesByTheConditionsOfTheState() {
        let rules = CatalogPushRules(states: ["done": CatalogPushRules.State(active: ["mac": [["front": .isSo(true)]]])])

        #expect(Self.told("done", [(-1, Bench.mac(front: false)), (5, Bench.mac(front: false))], rules: rules) == 10)
        #expect(Self.told("done", [(-1, Bench.mac(front: true)), (5, Bench.mac(front: true))], rules: rules) == nil)
    }

    private static func atMost(_ longest: Int, wait: Int = 10) -> CatalogPushRules {
        CatalogPushRules(states: ["blocked": CatalogPushRules.State(wait: wait, longest: longest), "done": CatalogPushRules.State(wait: wait, longest: longest)])
    }

    /// A question is held for a quarter of an hour at most, and then sent once, though they work on.
    @Test func messageIsHeldNoLongerThanThePhoneSays() {
        let works = Self.every(20, from: -20, to: 1_900) { _ in Bench.mac() }

        #expect(Self.messages("blocked", works, until: 2_000, rules: Self.atMost(900)) == [900])
        // What was seen is, all the same.
        #expect(Self.messages("done", works, until: 2_000, rules: Self.atMost(900)) == [])
        // Not before it lasted, and at once for none at all.
        #expect(Self.messages("blocked", works, until: 2_000, rules: Self.atMost(30, wait: 60)) == [60])
        #expect(Self.messages("blocked", works, until: 2_000, rules: Self.atMost(0)) == [10])
        // Somebody comes in the while in which it is tried: it is not taken back.
        #expect(Self.messages("blocked", [(20, Bench.mac())] + Self.every(20, from: 40, to: 1_900) { _ in Bench.mac() }, until: 2_000, rules: Self.atMost(15)) == [10])
    }

    /// Who left just before: the ten seconds after it do not come on top.
    @Test func whileAfterLeavingEndsWithIt() {
        let works = Self.every(20, from: -20, to: 880) { _ in Bench.mac() }

        #expect(Self.told("blocked", works + [(895, Bench.macGoes())], rules: Self.atMost(900)) == 900)
        #expect(Self.told("blocked", works + [(885, Bench.macGoes())], rules: Self.atMost(900)) == 895)
    }

    /// Whatever a phone says, nothing goes out in an agent's first half a minute.
    @Test func wakeIsWaitedForAlsoThen() {
        let works = Self.every(20, from: -20, to: 1_900) { _ in Bench.mac() }

        #expect(Self.told("blocked", works + [(890, .woke)], until: 2_000, rules: Self.atMost(900)) == 920)
    }

    /// Dropped is dropped: it was due long before.
    @Test func droppedIsNotSentAtTheEndOfTheLongest() {
        let rules = CatalogPushRules(states: ["done": CatalogPushRules.State(longest: 100, whileActive: ["mac": .drop], seen: ["mac": .never])])

        #expect(Self.told("done", Self.every(20, from: -20, to: 400) { _ in Bench.mac() }, rules: rules) == nil)
    }

    /// An input counts as seen only with the tab on the screen: another tab, or none, and an input
    /// from before it was heard of, show nothing.
    @Test func inputWithTheTabOnTheScreenShowsIt() {
        let rules = CatalogPushRules(states: ["done": CatalogPushRules.State(seen: ["mac": .inputVisible])])

        func told(_ word: PushHappening) -> Double? {
            Self.told("done", [(-20, Bench.mac(visible: [Self.tab])), (5, word), (6, Bench.macGoes(idle: 100))], rules: rules)
        }

        #expect(told(Bench.mac(visible: [Self.tab])) == nil)
        #expect(told(Bench.mac(visible: [Self.otherTab])) == 16)
        #expect(told(Bench.mac()) == 16)
        #expect(told(Bench.mac(idle: 8, visible: [Self.tab])) == 16)
        // Behind the window of another app it can be read all the same.
        #expect(told(Bench.mac(front: false, visible: [Self.tab])) == nil)
    }

    // MARK: Changed while something is held

    /// Rules that change decide from then on about what is held, too.
    @Test func newRulesCountForWhatIsHeld() {
        let send = PushHappening.subscribed(phone: Bench.phone, states: ["blocked"], rules: Self.rules(mac: .send), isReachedAnew: false)

        #expect(Self.told("blocked", Self.every(20, from: -20, to: 400) { _ in Bench.mac() } + [(100, send)]) == 110)
    }
}
