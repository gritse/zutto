//
//  PushDeciderOutcomeTests.swift
//  ZuttoAgentTests
//

import Testing
import ZuttoRelay
@testable import ZuttoAgent

/// What a program finished at or failed with, how a sending ends, and what is the same after
/// the agent started again, its watch was lost or its clock was set back.
struct PushDeciderOutcomeTests {
    private typealias Bench = PushDeciderBench

    // MARK: Done and error

    /// A program may go on to `idle` by itself, and what it finished is still news.
    @Test func doneStandsWhileTheProgramIsIdle() {
        var bench = Bench(wanting: ["done"])

        #expect(bench.hear(100, "done", ["working": 90, "done": 100]) == [])
        #expect(bench.hear(105, "idle", ["working": 90, "done": 100, "idle": 105]) == [])
        #expect(bench.pass(110) == [Bench.send(.done, 100)])
    }

    @Test func doneIsDroppedWhenTheProgramWorksOrIsBlocked() {
        for state in ["working", "blocked"] {
            var bench = Bench(wanting: ["done", "error"])

            #expect(bench.hear(100, "done", ["working": 90, "done": 100]) == [])
            #expect(bench.hear(105, state, ["working": 90, "done": 100].merging([state: 105]) { $1 }) == [])
            #expect(bench.next == nil)
            #expect(bench.pass(200) == [])
        }
    }

    /// As Escape at a question does it: `idle` with an older `done` behind it is no news.
    @Test func idleAfterWorkThatWasStoppedTellsNothing() {
        var bench = Bench(wanting: ["done"])
        let times = ["done": 41.295, "working": 74.278, "blocked": 74.324, "idle": 86.342]

        #expect(bench.hear(86.444, "idle", times) == [])
        #expect(bench.pass(500) == [])

        // Nor when all of it was heard as one step.
        bench = Bench(wanting: ["done"])
        #expect(bench.hear(41.4, "done", ["working": 13.368, "done": 41.295]) == [])
        #expect(bench.hear(86.444, "idle", times) == [])
        #expect(bench.pass(500) == [])
    }

    @Test func errorStandsAsDoneDoes() {
        var bench = Bench(wanting: ["error"])

        #expect(bench.hear(100, "error", ["working": 90, "error": 100]) == [])
        #expect(bench.hear(101, "idle", ["working": 90, "error": 100, "idle": 101]) == [])
        #expect(bench.pass(110) == [Bench.send(.error, 100)])
    }

    // MARK: How a sending ends

    @Test(arguments: [PushOutcome.refused, .unreachable, .noCertificates])
    func whatWasTriedLongEnoughCountsAsTold(outcome: PushOutcome) {
        var bench = Bench()
        let need = Bench.need(.blocked, 100)

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(710, .answered(need, phone: Bench.phone, outcome)) == [])
        #expect(bench.pass(2_000) == [])
        #expect(bench.decider.phones[0].told == [Bench.session: ["": ["blocked": Bench.at(100)]]])

        // The next need is tried at once: nothing arrived that a pause would follow.
        #expect(bench.hear(2_001, "blocked", ["blocked": 1_990]) == [Bench.send(.blocked, 1_990)])
    }

    @Test func phoneThatTookTheMachineOffIsForgotten() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100], session: Bench.otherSession) == [])
        #expect(bench.pass(110).count == 2)
        #expect(bench.take(111, .answered(Bench.need(.blocked, 100), phone: Bench.phone, .removed)) == [
            .withdraw(Bench.need(.blocked, 100, session: Bench.otherSession), phone: Bench.phone),
            .forget(phone: Bench.phone),
        ])
        #expect(bench.decider.phones.isEmpty)
    }

    /// The server knows no way to it for now: the phone is kept, each need is tried once, and
    /// after thirty days with nothing else it is forgotten.
    @Test func phoneThatIsUnknownForThirtyDaysIsForgotten() {
        let day = 24.0 * 3_600
        var bench = Bench(delay: 0)

        for (began, isForgotten) in [(100, false), (100 + 29 * day, false), (100 + 30 * day, true)] {
            #expect(bench.hear(began, "blocked", ["blocked": began]) == [Bench.send(.blocked, began)])

            let orders = bench.take(began, .answered(Bench.need(.blocked, began), phone: Bench.phone, .unknownAddress))

            #expect(orders == (isForgotten ? [.forget(phone: Bench.phone)] : []))
            #expect(bench.pass(began + 60) == [])
        }

        #expect(bench.decider.phones.isEmpty)
    }

    @Test func messageThatArrivesOrAPhoneThatAsksEndsTheThirtyDays() {
        var bench = Bench(delay: 0)
        let unknown = PushHappening.answered(Bench.need(.blocked, 100), phone: Bench.phone, .unknownAddress)

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [Bench.send(.blocked, 100)])
        #expect(bench.take(101, unknown) == [])
        #expect(bench.decider.phones[0].missingSince == Bench.at(101))
        #expect(bench.subscribe(102, ["blocked"], delay: 0) == [])
        #expect(bench.decider.phones[0].missingSince == nil)

        #expect(bench.hear(200, "blocked", ["blocked": 200]) == [Bench.send(.blocked, 200)])
        #expect(bench.take(201, .answered(Bench.need(.blocked, 200), phone: Bench.phone, .unknownAddress)) == [])
        #expect(bench.decider.phones[0].missingSince == Bench.at(201))
        #expect(bench.hear(300, "blocked", ["blocked": 300]) == [Bench.send(.blocked, 300)])
        #expect(bench.take(301, Bench.sent(.blocked, 300)) == [])
        #expect(bench.decider.phones[0].missingSince == nil)
    }

    /// What was withdrawn while the server took it did arrive.
    @Test func withdrawnMessageThatArrivedCountsAsTold() {
        var bench = Bench(wanting: ["blocked", "done"], delay: 0)
        let done = Bench.record("", "done", ["done": 100])
        let task = Bench.record("task", "blocked", ["blocked": 110])

        #expect(bench.take(100, .reported(session: Bench.session, records: [done])) == [Bench.send(.done, 100)])
        #expect(bench.take(110, .reported(session: Bench.session, records: [done, task])).count == 2)
        #expect(bench.take(111, Bench.sent(.done, 100)) == [])
        #expect(bench.take(112, Bench.sent(.blocked, 110, record: "task")) == [])
        #expect(bench.pass(500) == [])
    }

    /// The phone asks again with another address while a message goes to the old one: that one
    /// is sent the new way, and what the server says of the old address says nothing of the
    /// phone.
    @Test func answerOfAnOldAddressSaysNothingOfThePhone() {
        for late in [PushOutcome.removed, .unknownAddress, .refused, .unreachable, .noCertificates] {
            var bench = Bench()
            let need = Bench.need(.blocked, 100)

            #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
            #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
            #expect(bench.subscribe(111, ["blocked"], isReachedAnew: true) == [Bench.withdraw(.blocked, 100), Bench.send(.blocked, 100)])

            // Once nothing about it is on its way any more, it counts for nothing here. While
            // the message goes the new way, whoever sends tells the two apart.
            #expect(bench.hear(112, "working", ["blocked": 100, "working": 112]) == [Bench.withdraw(.blocked, 100)])
            #expect(bench.take(113, .answered(need, phone: Bench.phone, late)) == [])
            #expect(bench.decider.phones.map(\.phone) == [Bench.phone])
            #expect(bench.decider.phones[0].missingSince == nil)
        }
    }

    /// The same way again changes nothing, as a phone asks at each connection.
    @Test func askingAgainTheSameWayLeavesASendingAlone() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.subscribe(111, ["blocked"]) == [])
    }

    /// One the person asked for is about no need, and says as much of the phone.
    @Test func answerWithoutANeedIsAboutThePhoneAlone() {
        var bench = Bench()

        #expect(bench.take(10, .answered(nil, phone: Bench.phone, .unknownAddress)) == [])
        #expect(bench.decider.phones[0].missingSince == Bench.at(10))
        #expect(bench.take(20, .answered(nil, phone: Bench.phone, .sent)) == [])
        #expect(bench.decider.phones[0].missingSince == nil)
        #expect(bench.decider.phones[0].told.isEmpty)
        #expect(bench.take(30, .answered(nil, phone: Bench.phone, .removed)) == [.forget(phone: Bench.phone)])
        #expect(bench.take(31, .answered(nil, phone: Bench.phone, .removed)) == [])
    }

    // MARK: A phone that does not ask any more

    private static let day = 24 * 3_600.0

    /// It asks at each connection, and the file is not written for each.
    @Test func whenAPhoneLastAskedIsKeptToADay() {
        var bench = Bench()

        #expect(bench.decider.phones[0].asked == Bench.at(0))
        _ = bench.subscribe(100, ["blocked", "done"])
        #expect(bench.decider.phones[0].asked == Bench.at(0))
        _ = bench.subscribe(Self.day, ["blocked"])
        #expect(bench.decider.phones[0].asked == Bench.at(Self.day))
    }

    /// One whose key was taken away can never ask again. The hour is that of a clock that went
    /// ahead for a moment.
    @Test func phoneThatHasNotAskedForSixtyDaysIsForgotten() {
        var bench = Bench()

        #expect(bench.pass(59.9 * Self.day) == [])
        #expect(bench.next == nil)
        #expect(bench.pass(60 * Self.day) == [])
        #expect(bench.next == 60 * Self.day + 3_600)
        #expect(bench.pass(60 * Self.day + 3_600) == [.forget(phone: Bench.phone)])
        #expect(bench.decider.phones.isEmpty)
        #expect(bench.next == nil)
    }

    /// Nothing is told to one that will be forgotten, and what waited is once it asks.
    @Test func silentPhoneIsToldNothingUntilItAsks() {
        var bench = Bench()
        let late = 60 * Self.day

        #expect(bench.hear(late + 100, "blocked", ["blocked": late + 100]) == [])
        #expect(bench.pass(late + 110) == [])
        #expect(bench.pass(late + 1_000) == [])

        var asked = bench

        #expect(asked.subscribe(late + 1_100, ["blocked", "done"]) == [Bench.send(.blocked, late + 100)])
        #expect(asked.pass(late + 4_000) == [])

        #expect(bench.pass(late + 100 + 3_600) == [.forget(phone: Bench.phone)])
    }

    /// The machine started with a clock a year ahead: the question is told once that is right.
    @Test func questionWaitsForAClockThatIsSetRight() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(365 * Self.day) == [])
        #expect(bench.pass(200) == [Bench.send(.blocked, 100)])
    }

    /// The hour begins anew at a wake, which a clock that jumps ahead looks like, and at a
    /// start.
    @Test func hourBeginsAnewAtAWakeAndAStart() {
        let late = 60 * Self.day
        var bench = Bench()

        #expect(bench.pass(late) == [])
        #expect(bench.take(late + 3_000, .woke) == [])
        #expect(bench.pass(late + 3_600) == [])
        #expect(bench.next == late + 6_600)
        bench.startAgain(late + 6_000)
        #expect(bench.pass(late + 6_000) == [])
        #expect(bench.pass(late + 9_599) == [])
        #expect(bench.pass(late + 9_600) == [.forget(phone: Bench.phone)])
    }

    @Test func phoneThatAsksInTimeIsKept() {
        var bench = Bench()

        _ = bench.subscribe(0, ["blocked"], phone: Bench.otherPhone)
        #expect(bench.pass(60 * Self.day) == [])
        #expect(bench.subscribe(60 * Self.day + 60, ["blocked", "done"]) == [])
        #expect(bench.pass(60 * Self.day + 3_600) == [.forget(phone: Bench.otherPhone)])
        #expect(bench.decider.phones.map(\.phone) == [Bench.phone])
        #expect(bench.pass(119 * Self.day) == [])
        #expect(bench.decider.phones.count == 1)
    }

    /// A clock that is a year ahead when the machine starts, or years behind, and is set right.
    @Test func clockThatIsWrongForAWhileForgetsNobody() {
        var bench = Bench()

        #expect(bench.pass(365 * Self.day) == [])
        #expect(bench.pass(365 * Self.day + 600) == [])
        #expect(bench.pass(700) == [])
        #expect(bench.next == nil)
        #expect(bench.pass(5_000) == [])

        #expect(bench.pass(-3_000 * Self.day) == [])
        #expect(bench.subscribe(-3_000 * Self.day + 60, ["blocked", "done"]) == [])
        #expect(bench.pass(6_000) == [])
        #expect(bench.pass(12_000) == [])
        #expect(bench.decider.phones.map(\.asked) == [Bench.at(0)])
    }

    /// Kept without the moment it asked: it counts from the first start that notes it.
    @Test func phoneWithoutTheMomentItAskedCountsFromNow() {
        var bench = Bench()

        bench.decider.phones[0].asked = nil
        bench.startAgain(100)
        #expect(bench.pass(100) == [])
        #expect(bench.decider.phones[0].asked == Bench.at(100))
        bench.startAgain(10 * Self.day)
        #expect(bench.pass(10 * Self.day) == [])
        #expect(bench.decider.phones[0].asked == Bench.at(100))
    }

    // MARK: The agent starts again

    /// A need that was held for hours, as somebody was at the Mac, is not lost with the agent.
    @Test func needHeldForHoursOutlivesTheAgent() {
        var bench = Bench()

        #expect(bench.take(95, Bench.mac()) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])

        for minute in 1...600 {
            #expect(bench.take(95 + Double(minute) * 60, Bench.mac()) == [])
        }

        // The next agent knows what was kept, and nobody has told it yet who is there.
        bench.startAgain(36_099)

        #expect(bench.pass(36_100) == [])
        #expect(bench.take(36_101, Bench.mac()) == [])
        #expect(bench.hear(36_102, "blocked", ["blocked": 100]) == [])
        #expect(bench.take(36_200, Bench.macGoes()) == [])
        #expect(bench.pass(36_210) == [Bench.send(.blocked, 100)])
    }

    @Test func whatWasToldIsNotToldAgainAfterAStart() {
        var bench = Bench(wanting: ["blocked", "done"], delay: 0)

        #expect(bench.hear(100, "done", ["working": 90, "done": 100]) == [Bench.send(.done, 100)])
        #expect(bench.take(101, Bench.sent(.done, 100)) == [])

        bench.startAgain(150)

        #expect(bench.hear(200, "idle", ["working": 90, "done": 100, "idle": 150]) == [])
        #expect(bench.pass(1_000) == [])
    }

    /// The restart falls into the wait: nothing of it is lost, and nothing waits anew.
    @Test func waitGoesOnOverAStart() {
        var bench = Bench(delay: 60)

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])

        bench.startAgain(103)

        #expect(bench.hear(104, "blocked", ["blocked": 100]) == [])
        #expect(bench.next == 160)
        #expect(bench.pass(160) == [Bench.send(.blocked, 100)])
    }

    /// An update while somebody sits at the Mac, with a question that was held for hours: the
    /// holders' reports are there before any Zutto found the new agent.
    @Test func nothingHeldIsSentBeforeAZuttoCanSayWhoIsThere() {
        var bench = Bench()

        bench.startAgain(5_000)

        #expect(bench.hear(5_000.1, "blocked", ["blocked": 100]) == [])
        #expect(bench.next == 5_030)
        #expect(bench.take(5_004, Bench.mac()) == [])
        #expect(bench.pass(5_030) == [])
        #expect(bench.next == 5_134)
        #expect(bench.take(5_100, Bench.macGoes()) == [])
        #expect(bench.pass(5_110) == [Bench.send(.blocked, 100)])
    }

    /// Where nobody ever says that somebody is there, as on a Linux machine, it is half a
    /// minute later.
    @Test func whatStandsIsSentHalfAMinuteAfterAStart() {
        var bench = Bench()

        bench.startAgain(5_000)

        #expect(bench.hear(5_000.1, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(5_029.999) == [])
        #expect(bench.pass(5_030) == [Bench.send(.blocked, 100)])
    }

    /// What a phone was told of sessions that are gone is not kept for good.
    @Test func whatWasToldGoesWithTheSessionAndTheRecord() {
        var bench = Bench(delay: 0)

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [Bench.send(.blocked, 100)])
        #expect(bench.take(100, Bench.sent(.blocked, 100)) == [])

        var later = bench

        later.startAgain(101, sessions: [Bench.otherSession])
        #expect(later.decider.phones[0].told.isEmpty)
        #expect(bench.take(101, .reported(session: Bench.session, records: [])) == [])
        #expect(bench.decider.phones[0].told.isEmpty)
    }

    // MARK: Holders that say no times, and lost watches

    /// A holder from before 0.1.9: how long the first state it says has lasted is not known.
    @Test func recordWithoutTimesCountsFromAChangeTheAgentSaw() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", nil) == [])
        #expect(bench.pass(200) == [])
        #expect(bench.decider.waiting == 1)
        #expect(bench.hear(300, "working", nil) == [])
        #expect(bench.hear(400, "blocked", nil) == [])
        #expect(bench.pass(410) == [Bench.send(.blocked, 400)])
    }

    @Test func lostWatchHasEverythingWait() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.take(105, .watchLost(session: Bench.session)) == [])
        #expect(bench.next == nil)
        #expect(bench.pass(200) == [])
        #expect(bench.hear(300, "blocked", ["blocked": 100]) == [Bench.send(.blocked, 100)])
    }

    /// What is being sent goes on while the watch is lost, and is withdrawn once the next one
    /// says that it ended.
    @Test func lostWatchLeavesASendingAlone() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(111, .watchLost(session: Bench.session)) == [])
        #expect(bench.hear(120, "working", ["blocked": 100, "working": 115]) == [Bench.withdraw(.blocked, 100)])
    }

    /// The next watch of an older holder says the state without the time the last one took.
    @Test func nextWatchOfAnOlderHolderKeepsTheTime() {
        var bench = Bench()

        #expect(bench.hear(90, "working", nil) == [])
        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.take(105, .watchLost(session: Bench.session)) == [])
        #expect(bench.hear(106, "blocked", nil) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(111, Bench.sent(.blocked, 100)) == [])
        #expect(bench.pass(500) == [])
    }

    /// What a phone switched off meanwhile is not tried any more, whether it stands or not.
    @Test func lostWatchDoesNotKeepWhatAPhoneSwitchedOff() {
        var bench = Bench()

        #expect(bench.hear(100, "blocked", ["blocked": 100]) == [])
        #expect(bench.pass(110) == [Bench.send(.blocked, 100)])
        #expect(bench.take(111, .watchLost(session: Bench.session)) == [])
        #expect(bench.subscribe(112, ["done"]) == [Bench.withdraw(.blocked, 100)])
    }

    // MARK: A clock that is set back

    @Test func clockSetBackHidesNothingAndRepeatsNothing() {
        var bench = Bench(delay: 0)

        #expect(bench.hear(10_000, "blocked", ["blocked": 10_000]) == [Bench.send(.blocked, 10_000)])
        #expect(bench.take(10_000, Bench.sent(.blocked, 10_000)) == [])

        // An hour back: the same question is not told again, and the next one, whose time
        // is an earlier one, is.
        #expect(bench.pass(6_400) == [])
        #expect(bench.hear(6_500, "blocked", ["working": 6_450, "blocked": 6_500]) == [Bench.send(.blocked, 6_500)])
    }

    @Test func clockSetBackInTheWaitDoesNotMakeItLonger() {
        var bench = Bench()

        #expect(bench.hear(10_000, "blocked", ["blocked": 10_000]) == [])
        #expect(bench.pass(6_400) == [])
        #expect(bench.next == 6_410)
        #expect(bench.pass(6_410) == [Bench.send(.blocked, 10_000)])
    }

    @Test func clockSetBackKeepsNobodyPresentForLonger() {
        var bench = Bench(delay: 0)

        #expect(bench.take(10_000, Bench.mac()) == [])
        #expect(bench.hear(10_001, "blocked", ["blocked": 10_001]) == [])
        #expect(bench.pass(6_400) == [])
        // A second of the two minutes was over, and ten more follow.
        #expect(bench.next == 6_529)
        #expect(bench.pass(6_529) == [Bench.send(.blocked, 10_001)])
    }

    /// A phone that asked by the clock as it was is told what begins by the clock as it is,
    /// and still not what stood before it asked.
    @Test func clockSetBackBeforeThePhonesWishBeginsTheWishNow() {
        var bench = Bench(wanting: [])

        #expect(bench.hear(9_000, "blocked", ["blocked": 9_000]) == [])
        #expect(bench.subscribe(10_000, ["blocked"], delay: 0) == [])

        // The first that is heard by the clock as it is began a moment before it is heard.
        #expect(bench.hear(6_600.1, "blocked", ["working": 6_550, "blocked": 6_600]) == [Bench.send(.blocked, 6_600)])
        #expect(bench.take(6_601, Bench.sent(.blocked, 6_600)) == [])
        #expect(bench.pass(9_500) == [])
    }

    /// The same of a session that no watch told anything of yet when the clock was set back.
    @Test func clockSetBackBeforeASessionIsHeardStillHidesWhatStoodBefore() {
        var bench = Bench()

        #expect(bench.subscribe(10_000, ["blocked", "done"], delay: 0) == [])
        bench.startAgain(6_400)
        #expect(bench.hear(6_401, "done", ["working": 8_000, "done": 9_000]) == [])
        #expect(bench.pass(6_500) == [])
        #expect(bench.hear(6_600, "blocked", ["working": 6_599, "blocked": 6_600]) == [Bench.send(.blocked, 6_600)])
    }

    /// A failure that ended in its wait does not come back with what the program does next, whose
    /// times are earlier ones since the clock was set back.
    @Test func outcomeThatEndedDoesNotStandAgainByAClockSetBack() {
        var bench = Bench(wanting: ["error", "done"])

        #expect(bench.hear(10_000, "error", ["working": 9_990, "error": 10_000]) == [])
        #expect(bench.hear(6_400, "working", ["working": 6_400, "error": 10_000]) == [])
        #expect(bench.hear(6_500, "done", ["working": 6_400, "error": 10_000, "done": 6_500]) == [])
        #expect(bench.pass(6_510) == [Bench.send(.done, 6_500)])
        #expect(bench.take(6_511, Bench.sent(.done, 6_500)) == [])
        #expect(bench.pass(9_000) == [])
    }

    /// `done` stands though the work before it has a later time by the clock as it was.
    @Test func doneAfterAClockSetBackStandsWhileIdle() {
        var bench = Bench(wanting: ["done"])

        #expect(bench.hear(10_000, "working", ["working": 10_000]) == [])
        #expect(bench.hear(6_400, "done", ["working": 10_000, "done": 6_400]) == [])
        #expect(bench.hear(6_405, "idle", ["working": 10_000, "done": 6_400, "idle": 6_405]) == [])
        #expect(bench.pass(6_410) == [Bench.send(.done, 6_400)])
    }
}
