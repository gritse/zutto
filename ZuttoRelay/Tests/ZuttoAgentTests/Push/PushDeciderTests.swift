//
//  PushDeciderTests.swift
//  ZuttoAgentTests
//

import Testing
import ZuttoRelay
@testable import ZuttoAgent

/// Which phone is told what, and when: each row of the table at `PushDecider`, and what the
/// states of a program do in fact.
struct PushDeciderTests {
    private typealias Bench = PushDeciderBench

    // MARK: A state begins and ends

    @Test func stateIsToldOnceItLastedTheDelay() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["working": 90, "blocked": 100]) == [])
        #expect(bench.next == 110)
        #expect(bench.pass(109.999) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.next == nil)

        // While it is sent, and once it arrived, nothing more follows from it.
        #expect(bench.pass(115) == [])
        #expect(bench.take(116, Bench.sent(.blocked, 100)) == [])
        #expect(bench.pass(1_000) == [])
        #expect(bench.next == nil)
    }

    @Test func stateThatEndsInTheWaitIsNotTold() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.hear(105, "working", ["blocked": 100, "working": 105]) == [])
        #expect(bench.next == nil)
        #expect(bench.pass(200) == [])
    }

    @Test func whatIsBeingSentIsWithdrawnWhenItEnds() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.hear(120, "working", ["blocked": 100, "working": 120]) == [Bench.withdraw(.blocked, 100)])
        #expect(bench.pass(200) == [])
    }

    @Test func sessionThatEndsTakesEverythingWithIt() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.take(105, .ended(session: Bench.session)) == [])
        #expect(bench.next == nil)

        #expect(bench.hear(200, "blocked", ["blocked": 200]) == [])
        #expect(bench.pass(210) == [Bench.send(.blocked, 200)])
        #expect(bench.take(211, .ended(session: Bench.session)) == [Bench.withdraw(.blocked, 200)])
        #expect(bench.decider.phones[0].told.isEmpty)
    }

    /// A program that ended clears its record.
    @Test func recordThatGoesTakesItsNeedWithIt() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(111, .reported(session: Bench.session, records: [])) == [Bench.withdraw(.blocked, 100)])
    }

    @Test func delayIsThePhonesAndKeptWithinItsBounds() {
        for (asked, wait) in [(nil, 10), (0, 0), (60, 60), (-5, 0), (100_000, 600)] as [(Int?, Double)] {
            var bench = Bench(delay: asked)
            let orders = bench.hear(100, "blocked", ["blocked": 100])

            #expect(orders == (wait == 0 ? [Bench.send(.blocked, 100)] : []))
            #expect(bench.next == (wait == 0 ? nil : 100 + wait))
        }
    }

    // MARK: It begins again

    /// As Claude Code asks two questions of one turn: 46 ms of work between them, which the
    /// agent is told as one step from `blocked` to `blocked` with another time.
    @Test func secondQuestionRightAfterTheFirstIsAnotherNeed() {
        var bench = Bench()

        #expect(bench.hear(21.112, "blocked", ["working": 20.276, "blocked": 21.112]) == [])
        #expect(bench.pass(31.2) == [Bench.send(.blocked, 21.112)])
        #expect(bench.take(31.3, Bench.sent(.blocked, 21.112)) == [])

        // It is told as the first one was, after a wait of its own, and not before the
        // pause between two is over.
        #expect(bench.hear(34.426, "blocked", ["working": 34.278, "blocked": 34.324]) == [])
        #expect(bench.pass(44.324) == [])
        #expect(bench.next == 61.3)
        #expect(bench.pass(61.3) == [Bench.send(.blocked, 34.324)])
    }

    @Test func secondQuestionInTheWaitBeginsTheWaitAnew() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.hear(105.046, "blocked", ["working": 105, "blocked": 105.046]) == [])
        #expect(bench.pass(110) == [])
        #expect(bench.next == 115.046)
        #expect(bench.pass(115.046) == [Bench.send(.blocked, 105.046)])
    }

    /// While the first one is tried, the second takes its place once its own wait is over.
    @Test func secondQuestionWithdrawsTheFirst() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.hear(112, "blocked", ["working": 111, "blocked": 112]) == [Bench.withdraw(.blocked, 100)])
        #expect(bench.pass(122) == [Bench.send(.blocked, 112)])
    }

    // MARK: Somebody is at the Mac

    @Test func needIsHeldWhileSomebodyIsThereAndSentWhenTheyLeave() {
        var bench = Bench()

        #expect(bench.take(95, .present(zutto: "a", seconds: 150)) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [])
        #expect(bench.next == 245)
        #expect(bench.take(155, .present(zutto: "a", seconds: 150)) == [])
        #expect(bench.next == 305)
        #expect(bench.take(200, .present(zutto: "a", seconds: 0)) == [Bench.send(.blocked, 100)])
    }

    /// A Mac that fell asleep says nothing any more, and silences nobody for good.
    @Test func presenceEndsByItself() {
        var bench = Bench()

        #expect(bench.take(95, .present(zutto: "a", seconds: 150)) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(244.999) == [])
        #expect(bench.pass(245) == [Bench.send(.blocked, 100)])
    }

    @Test func heldNeedThatIsAnsweredIsNotSent() {
        var bench = Bench()

        #expect(bench.take(95, .present(zutto: "a", seconds: 150)) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.hear(130, "working", ["blocked": 100, "working": 130]) == [])
        #expect(bench.take(200, .present(zutto: "a", seconds: 0)) == [])
    }

    /// They see it at the Mac now. If they leave without an answer, the phone is told then.
    @Test func whoComesBackWhileItIsTriedHasItHeld() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(120, .present(zutto: "a", seconds: 150)) == [Bench.withdraw(.blocked, 100)])
        #expect(bench.next == 270)
        #expect(bench.take(200, .present(zutto: "a", seconds: 0)) == [Bench.send(.blocked, 100)])
    }

    /// The lid is opened in the morning: what was held in the evening is not sent to who opened
    /// it, nor is what was being tried. If nobody touches the Mac, it is sent a little later.
    @Test func whoOpensTheLidIsNotTold() {
        var bench = Bench()

        #expect(bench.take(90, .present(zutto: "a", seconds: 150)) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])

        #expect(bench.take(30_000, .woke) == [])
        #expect(bench.next == 30_030)
        #expect(bench.take(30_005, .present(zutto: "a", seconds: 0)) == [])

        var touched = bench

        #expect(touched.take(30_010, .present(zutto: "a", seconds: 150)) == [])
        #expect(touched.pass(30_030) == [])

        #expect(bench.pass(30_030) == [Bench.send(.blocked, 100)])
        #expect(bench.take(60_000, .woke) == [Bench.withdraw(.blocked, 100)])
        #expect(bench.pass(60_030) == [Bench.send(.blocked, 100)])
    }

    // What finished while somebody was there.

    /// Plays a person whose last input was at these moments, as their Zutto tells it: every
    /// minute, and once more when there was none for two minutes. A tab finishes meanwhile.
    ///
    /// - Returns: When the phone was told, or `nil`.
    private static func told(finished: Double, inputs: [Double], state: String = "done") -> Double? {
        var bench = Bench(wanting: ["blocked", "error", "done"])
        var nextWord = 0.0
        var isThere = false

        for second in stride(from: 90.0, through: 1_000, by: 1) {
            var orders: [PushOrder] = []

            if second == finished {
                orders += bench.hear(second, state, ["working": second - 5, state: second])
            }

            if let last = inputs.last(where: { $0 <= second }), second >= nextWord {
                let idle = second - last

                if idle < 120 {
                    orders += bench.take(second, .present(zutto: "a", seconds: 150, idle: Int(idle)))
                    nextWord = second + min(60, 120 - idle)
                    isThere = true
                } else if isThere {
                    orders += bench.take(second, .present(zutto: "a", seconds: 0, idle: Int(idle)))
                    isThere = false
                }
            }

            orders += bench.pass(second)

            if !orders.isEmpty {
                return second
            }
        }

        return nil
    }

    /// The last input is at 100 s, and the person gets up. Until 220 s they are said to be
    /// there: what finished before they got up they saw, and the rest they are told once they
    /// are gone.
    @Test(arguments: [(90.0, nil), (105, 220), (130, 220), (170, 220), (205, 220), (211, 221), (230, 240)] as [(Double, Double?)])
    func whatFinishesAfterTheyGotUpIsTold(finished: Double, told: Double?) {
        #expect(Self.told(finished: finished, inputs: [100]) == told)
    }

    /// Who types on all the time sees each tab that finishes.
    @Test(arguments: [105.0, 130, 170, 205, 330])
    func whoTypesOnSawIt(finished: Double) {
        #expect(Self.told(finished: finished, inputs: Array(stride(from: 95, through: 1_000, by: 7))) == nil)
    }

    /// They come back within the two minutes, and then leave.
    @Test func whoComesBackSeesIt() {
        #expect(Self.told(finished: 130, inputs: [100, 200]) == nil)
        #expect(Self.told(finished: 210, inputs: [100, 200]) == 320)
    }

    /// A question and a failure are told when they leave, seen or not.
    @Test func questionAndFailureAreToldWhenTheyLeave() {
        for state in ["blocked", "error"] {
            #expect(Self.told(finished: 95, inputs: [100], state: state) == 220)
            #expect(Self.told(finished: 130, inputs: [100], state: state) == 220)
        }
    }

    /// Of two Macs the newest input counts, whichever says it last.
    @Test func newestInputOfTwoMacsCounts() {
        var bench = Bench(wanting: ["done"])

        #expect(bench.hear(100, "done", ["working": 95, "done": 100]) == [])
        #expect(bench.take(105, .present(zutto: "a", seconds: 150, idle: 50)) == [])
        #expect(bench.decider.phones[0].told.isEmpty)
        #expect(bench.take(106, .present(zutto: "b", seconds: 150, idle: 2)) == [])
        #expect(!bench.decider.phones[0].told.isEmpty)
        #expect(bench.take(107, .present(zutto: "a", seconds: 150, idle: 52)) == [])

        // Finished after both.
        #expect(bench.hear(110, "done", ["working": 108, "done": 110]) == [])
        #expect(bench.take(111, .present(zutto: "a", seconds: 0, idle: 56)) == [])
        #expect(bench.take(125, .present(zutto: "b", seconds: 0, idle: 21)) == [Bench.send(.done, 110)])
    }

    /// The lid is closed: a moment before, a tab finished under their eyes, and one after their
    /// last key.
    @Test func closedLidTellsWhatFinishedAfterTheLastKey() {
        var bench = Bench(wanting: ["done"], delay: 0)

        #expect(bench.take(90, .present(zutto: "a", seconds: 150)) == [])
        #expect(bench.hear(95, "done", ["working": 91, "done": 95]) == [])
        #expect(bench.hear(103, "done", ["working": 91, "done": 103], session: Bench.otherSession) == [])
        #expect(bench.take(105, .present(zutto: "a", seconds: 0, idle: 5)) == [Bench.send(.done, 103, session: Bench.otherSession)])
    }

    /// Each phone by what it wants: one that does not want it has nothing noted, and when it
    /// wants it later, that begins then.
    @Test func whatFinishedIsNotedForThePhonesThatWantIt() {
        var bench = Bench(wanting: ["blocked"])

        #expect(bench.subscribe(0, ["done"], delay: 60, phone: Bench.otherPhone) == [])
        #expect(bench.hear(100, "done", ["working": 95, "done": 100]) == [])
        #expect(bench.take(105, .present(zutto: "a", seconds: 600)) == [])
        #expect(bench.decider.phones.map(\.told.isEmpty) == [true, false])

        #expect(bench.subscribe(200, ["blocked", "done"]) == [])
        #expect(bench.take(300, .present(zutto: "a", seconds: 0)) == [])
        #expect(bench.pass(1_000) == [])
    }

    /// Nobody is known to have seen anything in the half a minute after a start or a wake: what
    /// finished waits. A word that somebody touched the Mac since makes it seen.
    @Test func whatFinishedWaitsAfterAStartAndAWake() {
        for isStart in [true, false] {
            var bench = Bench(wanting: ["done"])

            #expect(bench.hear(100, "done", ["working": 95, "done": 100]) == [])

            if isStart {
                bench.startAgain(105)
                #expect(bench.hear(105, "done", ["working": 95, "done": 100]) == [])
            } else {
                #expect(bench.take(105, .woke) == [])
            }

            #expect(bench.pass(120) == [])
            #expect(bench.decider.phones[0].told.isEmpty)

            var seen = bench

            #expect(seen.take(125, .present(zutto: "a", seconds: 150, idle: 3)) == [])
            #expect(!seen.decider.phones[0].told.isEmpty)
            #expect(seen.take(130, .present(zutto: "a", seconds: 0, idle: 8)) == [])
            #expect(seen.pass(1_000) == [])

            #expect(bench.pass(135) == [Bench.send(.done, 100)])
        }
    }

    /// An update of the agent while they sit there, and then they leave.
    @Test func whatFinishedUnderTheirEyesIsNotToldByTheNextAgent() {
        var bench = Bench(wanting: ["done"])

        #expect(bench.hear(100, "done", ["working": 95, "done": 100]) == [])
        #expect(bench.take(105, .present(zutto: "a", seconds: 150)) == [])
        bench.startAgain(120)
        #expect(bench.hear(121, "done", ["working": 95, "done": 100]) == [])
        #expect(bench.pass(150) == [])
        #expect(bench.pass(1_000) == [])
    }

    /// Somebody comes back while the phone is about to be told.
    @Test func whatFinishedAndIsTriedCountsAsToldOnceTheyAreBack() {
        var bench = Bench(wanting: ["done"])

        #expect(bench.hear(100, "done", ["working": 95, "done": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.done, 100)])
        #expect(bench.take(115, .present(zutto: "a", seconds: 150)) == [Bench.withdraw(.done, 100)])
        #expect(bench.take(120, .present(zutto: "a", seconds: 0, idle: 5)) == [])
        #expect(bench.pass(1_000) == [])
    }

    @Test func oneOfTwoZuttosIsEnough() {
        var bench = Bench()

        #expect(bench.take(95, .present(zutto: "a", seconds: 150)) == [])
        #expect(bench.take(95, .present(zutto: "b", seconds: 60)) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.take(120, .present(zutto: "a", seconds: 0)) == [])
        #expect(bench.next == 155)
        #expect(bench.pass(155) == [Bench.send(.blocked, 100)])
    }

    @Test func presenceIsBoundedInLengthAndNumber() {
        var bench = Bench()

        #expect(bench.take(0, .present(zutto: "long", seconds: 1_000_000)) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.next == 600)

        for number in 0..<40 {
            #expect(bench.take(200, .present(zutto: "\(number)", seconds: 60)) == [])
        }

        #expect(bench.decider.presences.count == 16)
        #expect(bench.decider.presences["long"] != nil)
    }

    // MARK: What a phone wants

    @Test func whatStoodBeforeThePhoneAskedIsNotTold() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": -500]) == [])
        #expect(bench.next == nil)
        #expect(bench.pass(1_000) == [])
    }

    /// A state that is switched on later begins then: not every tab that finished last week
    /// is told at once.
    @Test func stateSwitchedOnLaterBeginsThen() {
        var bench = Bench()

        #expect(bench.hear(100, "done", ["working": 90, "done": 100]) == [])
        #expect(bench.pass(200) == [])
        #expect(bench.subscribe(300, ["blocked", "done"], delay: 10) == [])
        #expect(bench.pass(1_000) == [])
        #expect(bench.decider.phones[0].since == ["blocked": Bench.at(0), "done": Bench.at(300)])

        #expect(bench.hear(1_100, "done", ["working": 1_050, "done": 1_100]) == [])
        #expect(bench.pass(1_110) == [Bench.send(.done, 1_100)])
    }

    /// A phone asks at each connection, which changes nothing.
    @Test func askingAgainKeepsWhatWaitsAndWhatWasTold() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.subscribe(105, ["blocked"], delay: 10) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(111, Bench.sent(.blocked, 100)) == [])
        #expect(bench.subscribe(200, ["blocked"], delay: 10) == [])
        #expect(bench.pass(300) == [])
        #expect(bench.decider.phones.count == 1)
    }

    @Test func stateSwitchedOffIsWithdrawn() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.subscribe(111, [], delay: 10) == [Bench.withdraw(.blocked, 100)])
        #expect(bench.pass(200) == [])
    }

    @Test func phoneThatLeavesIsToldNothingMore() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(111, .unsubscribed(phone: Bench.phone)) == [Bench.withdraw(.blocked, 100)])
        #expect(bench.decider.phones.isEmpty)
        #expect(bench.take(112, Bench.sent(.blocked, 100)) == [])
        #expect(bench.take(113, .unsubscribed(phone: Bench.phone)) == [])
    }

    /// A word for a state that is not known is kept and does nothing.
    @Test func unknownStateDoesNothing() {
        var bench = Bench(wanting: ["blocked", "sleeping"])

        #expect(bench.hear(100, "sleeping", ["sleeping": 100]) == [])
        #expect(bench.pass(200) == [])
        #expect(bench.decider.phones[0].states == ["blocked", "sleeping"])
    }

    /// Each phone has its own wait and its own states, and is told for itself.
    @Test func twoPhonesAreToldEachByItsOwnWishes() {
        var bench = Bench()

        #expect(bench.subscribe(0, ["blocked", "done"], delay: 60, phone: Bench.otherPhone) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(111, Bench.sent(.blocked, 100)) == [])
        #expect(bench.next == 160)
        #expect(bench.pass(160) == [Bench.send(.blocked, 100, to: Bench.otherPhone)])
        #expect(bench.take(161, Bench.sent(.blocked, 100, to: Bench.otherPhone)) == [])

        #expect(bench.hear(300, "done", ["blocked": 100, "working": 200, "done": 300]) == [])
        #expect(bench.pass(1_000) == [Bench.send(.done, 300, to: Bench.otherPhone)])
    }

    @Test func oneOfTwoPhonesLeavesTheOtherAlone() {
        var bench = Bench()

        #expect(bench.subscribe(0, ["blocked"], delay: 10, phone: Bench.otherPhone) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100), Bench.send(.blocked, 100, to: Bench.otherPhone)])
        #expect(bench.take(111, .unsubscribed(phone: Bench.phone)) == [Bench.withdraw(.blocked, 100)])
        #expect(bench.decider.phones.map(\.phone) == [Bench.otherPhone])
    }

    // MARK: Which record, and which first

    /// A task counts while it is blocked, as in the apps, and only beside the program's own
    /// record.
    @Test func blockedTaskIsToldAndOtherwiseDoesNotCount() {
        var bench = Bench(wanting: ["blocked", "error", "done"])
        let task = Bench.record("task", "blocked", ["blocked": 100])

        #expect(bench.take(100, .reported(session: Bench.session, records: [task])) == [])
        #expect(bench.pass(200) == [])
        #expect(bench.decider.waiting == 0)

        let program = Bench.record("", "working", ["working": 90])

        #expect(bench.take(200, .reported(session: Bench.session, records: [program, task])) == [Bench.send(.blocked, 100, record: "task")])
        #expect(bench.decider.waiting == 1)

        let failed = Bench.record("task", "error", ["blocked": 100, "error": 210])

        #expect(bench.take(210, .reported(session: Bench.session, records: [program, failed])) == [Bench.withdraw(.blocked, 100, record: "task")])
        #expect(bench.pass(500) == [])
    }

    @Test func mostUrgentIsToldFirstAndTheNextAfterAPause() {
        var bench = Bench(wanting: ["blocked", "error", "done"], delay: 0)
        let done = Bench.record("", "done", ["working": 90, "error": 95, "done": 100])
        let task = Bench.record("task", "blocked", ["blocked": 100])

        #expect(bench.take(100, .reported(session: Bench.session, records: [done, task])) == [Bench.send(.blocked, 100, record: "task")])
        #expect(bench.take(101, Bench.sent(.blocked, 100, record: "task")) == [])
        #expect(bench.next == 131)
        #expect(bench.pass(131) == [Bench.send(.error, 95)])
        #expect(bench.take(132, Bench.sent(.error, 95)) == [])
        #expect(bench.pass(162) == [Bench.send(.done, 100)])
    }

    /// A question does not wait behind a message about something finished that is tried for
    /// minutes.
    @Test func moreUrgentNeedOvertakesTheOneThatIsTried() {
        var bench = Bench(wanting: ["blocked", "done"], delay: 0)
        let done = Bench.record("", "done", ["working": 90, "done": 100])
        let task = Bench.record("task", "blocked", ["blocked": 110])

        #expect(bench.take(100, .reported(session: Bench.session, records: [done])) == [Bench.send(.done, 100)])
        #expect(bench.take(110, .reported(session: Bench.session, records: [done, task])) == [
            Bench.withdraw(.done, 100), Bench.send(.blocked, 110, record: "task"),
        ])

        // What was withdrawn still stands, and has its turn.
        #expect(bench.take(111, Bench.sent(.blocked, 110, record: "task")) == [])
        #expect(bench.pass(141) == [Bench.send(.done, 100)])
    }

    @Test func pauseIsOfOneSessionAlone() {
        var bench = Bench(delay: 0)

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [Bench.send(.blocked, 100)])
        #expect(bench.take(100, Bench.sent(.blocked, 100)) == [])
        #expect(bench.hear(101, "blocked", ["blocked": 101], session: Bench.otherSession) == [
            Bench.send(.blocked, 101, session: Bench.otherSession),
        ])
        #expect(bench.decider.waiting == 2)
    }
}
