//
//  RealToldTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// When a phone is told, by Zutto's own agent, of what the person does in the app: the engine
/// says facts over a real connection, and the agent decides by them and by the rules the phone
/// handed it. Each test has an agent of its own, and they run beside one another, as each waits
/// half a minute for its agent's start alone.
///
/// The times are the usual rules' (`CatalogPushRules.usual`): 10 s before anything is told, 20 s for a connection that is gone, 60 s for one that says
/// nothing. A second or two on top is the agent's way to the door.
@MainActor
@Suite(.enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(4)))
struct RealToldTests {
    /// The app spoke as it saw it: nothing depends on a last word.
    @Test func whatFinishedOnTheScreenIsNotTold() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        try await phone.report("done", in: 1)
        phone.leave()
        try await phone.staysQuiet(for: .seconds(24), "finished on the screen, left")

        await phone.end()
    }

    @Test func whatFinishedOnTheScreenIsNotToldThoughTheAppIsKilled() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        try await phone.report("done", in: 1)
        _ = try phone.isCut()
        try await phone.staysQuiet(for: .seconds(36), "finished on the screen, killed without a word")

        await phone.end()
    }

    /// A question that was looked at was seen, also when it is left without an answer.
    @Test func aQuestionOnTheScreenIsNotTold() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        try await phone.report("blocked", in: 1)
        try await phone.staysQuiet(for: .seconds(13), "a question on the screen, looked at")
        phone.leave()
        try await phone.staysQuiet(for: .seconds(24), "a question on the screen, left")

        await phone.end()
    }

    @Test func aQuestionOnTheScreenIsNotToldThoughTheAppIsKilled() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        try await phone.report("blocked", in: 1)
        _ = try phone.isCut()
        try await phone.staysQuiet(for: .seconds(36), "a question on the screen, killed without a word")

        await phone.end()
    }

    /// Control Centre over the tab: what was there before was seen, however long it stays open.
    @Test func aQuestionFromBeforeControlCentreIsNotTold() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        try await phone.report("blocked", in: 1)
        phone.store.resignedActive()
        try await phone.staysQuiet(for: .seconds(24), "a question, then Control Centre")

        await phone.end()
    }

    /// What comes while it is open was seen by nobody.
    @Test func aQuestionUnderControlCentreIsTold() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        phone.store.resignedActive()
        try await phone.isTold(9.5 ... 12, since: phone.report("blocked", in: 1), "a question under Control Centre")

        await phone.end()
    }

    /// With a banner, as the app is in front: what happens there is not on the screen.
    @Test(arguments: ["done", "blocked"])
    func whatHappensInAnotherTabIsTold(state: String) async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        try await phone.isTold(9.5 ... 12, since: phone.report(state, in: 2), "\(state) in another tab, app in front")

        await phone.end()
    }

    @Test(arguments: ["done", "blocked"])
    func whatHappensBehindTheCardsIsTold(state: String) async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        try phone.showsCards(true)
        try await phone.isTold(9.5 ... 12, since: phone.report(state, in: 1), "\(state) behind the cards")

        await phone.end()
    }

    @Test(arguments: ["done", "blocked"])
    func whatHappensUnderASheetIsTold(state: String) async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        phone.store.isUnderASheet(true)
        try await phone.isTold(9.5 ... 12, since: phone.report(state, in: 1), "\(state) under a sheet")

        await phone.end()
    }

    /// They come to it before the ten seconds are over.
    @Test func whatFinishedIsNotToldOnceItsTabIsOpened() async throws {
        let phone = try await WatchedPhone()

        try await phone.report("done", in: 1)
        try await phone.open(1)
        phone.leave()
        try await phone.staysQuiet(for: .seconds(22), "finished, then its tab opened, left")

        await phone.end()
    }

    /// Swiped through on the way to another tab: a question that was on the screen for a blink was
    /// not seen.
    @Test func aQuestionThatWasGlancedAtIsTold() async throws {
        let phone = try await WatchedPhone()
        let asked = try await phone.report("blocked", in: 1)

        try await phone.glance(at: 1)
        try await Task.sleep(for: .milliseconds(400))
        try await phone.open(2)
        try await phone.isTold(9.5 ... 12, since: asked, "a question, on the screen for a blink")

        await phone.end()
    }

    /// The app goes on taking the tab for open, and never hears that it finished. The agent's last
    /// word from it is as old as the tab is open.
    @Test func whatFinishesOnAConnectionThatStandsStillIsTold() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)

        // The word that the tab is on the screen is on its way: an agent that never had it tells
        // after ten seconds, and rightly.
        try await Task.sleep(for: .seconds(1))
        try phone.network.become("freeze")
        try await phone.isTold(58 ... 74, since: phone.report("done", in: 1, isHeard: false), "finished, the connection stands still")

        await phone.end()
    }

    /// The word that the tab is on the screen was under way as it finished: the app had not heard
    /// of it, and the person had not seen it.
    @Test func aWordFromBeforeItFinishedShowsNothing() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        phone.store.isUnderASheet(true)
        try await Task.sleep(for: .seconds(1))
        try phone.network.become("slow 2500")

        // On its way for two and a half seconds, and the event back as long.
        phone.store.isUnderASheet(false)
        #expect(await phone.made.eventually { phone.store.state.lookedAt != nil })

        let finished = try await phone.report("done", in: 1, isHeard: false)

        try await Task.sleep(for: .seconds(4))

        let cut = try phone.isCut()

        // Had it not arrived, it would be told ten seconds after it finished.
        #expect(cut - finished < .seconds(5))
        try await phone.isTold(29 ... 33, since: cut, "finished while a word was under way, since the connection went")

        await phone.end()
    }

    /// One computer under two names has one agent: the phone is told once, and what is on the
    /// screen under either name was seen.
    @Test func aMachineUnderTwoNamesIsOneMachine() async throws {
        let phone = try await WatchedPhone()
        let second = try await phone.addASecondName()

        try await phone.open(1, on: second)
        try await phone.report("done", in: 1)
        try await phone.staysQuiet(for: .seconds(13), "two names: finished on the screen, looked at")
        phone.leave()
        try await phone.staysQuiet(for: .seconds(14), "two names: finished on the screen, left")
        await phone.comeBack()
        try await phone.isTold(9.5 ... 12, since: phone.report("blocked", in: 2), "two names: a question in another tab")
        #expect(try phone.phonesOfTheAgent() == 1)

        await phone.end()
    }

    /// The tab is open under a name whose way dies without a word, and it finishes. The other name
    /// brings that, but not the picture, so nobody saw it. They leave before the app takes the way
    /// for dead, after which the other name tells this phone, of what begins from then on.
    @Test func whatOnlyTheOtherNameBringsIsTold() async throws {
        let phone = try await WatchedPhone()

        _ = try await phone.addASecondName()
        try await phone.open(1)
        try await Task.sleep(for: .seconds(1))
        try phone.network.become("freeze")

        try await phone.report("done", in: 1, isHeard: false)
        try await phone.staysQuiet(for: .seconds(3), "two names: finished, the tab's own way stands still")
        try await phone.isTold(9.5 ... 12, since: phone.leave(), "two names: finished, the tab's own way stood still, since they left")

        await phone.end()
    }

    /// The new agent counts its marks anew, and what the app had heard from the one before says
    /// nothing to it.
    @Test func afterAnotherStartOfTheAgentItIsTheSame() async throws {
        let phone = try await WatchedPhone()

        try await phone.open(1)
        await phone.made.stopAgent()

        let started = ContinuousClock.now

        try await phone.made.startAgent()
        #expect(await phone.made.eventually(within: .seconds(60)) { phone.states == ["working", "working"] && phone.store.state.watched != nil })
        try await phone.waitOutTheStart(since: started)

        // The sessions were started again, and took the next numbers.
        let number = try await phone.numberOfTheOpenTab()

        try await phone.report("done", in: number)
        phone.leave()
        try await phone.staysQuiet(for: .seconds(22), "another start: finished on the screen, left")
        await phone.comeBack()
        try await phone.isTold(9.5 ... 12, since: phone.report("blocked", in: 7 - number), "another start: a question in another tab")

        await phone.end()
    }
}
#endif
