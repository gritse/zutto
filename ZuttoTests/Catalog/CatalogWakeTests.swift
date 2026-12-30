//
//  CatalogWakeTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the handler of a machine in the list does once this Mac slept, against a fake
/// agent and time the test moves: nothing that was on its way counts as late, the
/// connection is asked at once, a second without a word is a suspicion and three give it
/// up as dead, and a try from before the sleep is made anew.
@MainActor
struct CatalogWakeTests {
    private static let machine = CatalogMachine.machine("Work")
    private static let create = CatalogRequest.create(id: 2, session: CatalogSamples.sessionID, in: CatalogSamples.workspaceID)

    private final class Run {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let timing = FakeRetryTiming()
        let handler: CatalogHandler
        var actions: [CatalogAction] = []

        init(_ times: CatalogHandler.Times = .listedMachine, of machine: CatalogMachine = CatalogWakeTests.machine) {
            handler = CatalogHandler(agent: agent, build: .tests, times: times, timing: timing, machine: machine)
            handler.onAction = { [unowned self] in actions.append($0) }
        }

        /// Connected, its heartbeat and the wait for a good connection under way.
        func connect() async {
            handler.execute(.connect(handler.machine))
            await settle(2)
        }

        /// Waits until this many waits are under way: the ones the handler has by then.
        func settle(_ waiting: Int) async {
            await waitUntil(timeout: .seconds(30)) { self.timing.waiting == waiting }

            #expect(timing.waiting == waiting)
        }

        /// The `ping`s of the looks after a sleep, and of the heartbeat.
        var checks: Int {
            agent.sent.count { $0.ask == CatalogRequest.pingWord && ($0.id ?? 0) <= CatalogOwnID.firstCheck }
        }

        var pings: Int {
            agent.sent.count { $0 == .ping(id: CatalogHandler.pingID) }
        }

        /// What was said of the connection, without that it was made.
        var said: [CatalogAction] {
            actions.filter { if case .connected = $0 { false } else { true } }
        }
    }

    // MARK: What was on its way through the sleep

    /// The `ping` that was on its way had no chance to be answered: it is not late, and
    /// the connection, which survived, is kept, with no suspicion.
    @Test func aPingOnItsWayThroughASleepIsNotLate() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()

        for _ in 0..<4 {
            run.timing.elapse(.milliseconds(1250))
            await run.settle(2)
        }

        #expect(run.pings == 1)

        run.agent.answersPings = true
        run.timing.elapse(.seconds(3600))
        await waitUntil(timeout: .seconds(30)) { run.checks == 1 }
        await waitUntil(timeout: .seconds(30)) { run.handler.check == nil }
        run.timing.elapse(.milliseconds(1250))
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 1 }

        #expect(run.said.count == 2)
        #expect(run.said.contains(.stayedConnected(Self.machine)))
        #expect(run.said.contains(.reached(Self.machine, isSameConnection: true)))
        #expect(run.agent.givenUp + run.agent.givenUpAsDead == 0)
        #expect(run.handler.isConnecting)

        run.handler.stop()
    }

    /// A request likewise, whose own limit counts from the wake. The look's `ping` goes
    /// out behind it.
    @Test func aRequestOnItsWayThroughASleepIsNotLate() async {
        let run = Run()

        run.agent.answersChanges = false
        await run.connect()
        run.handler.execute(.send(Self.machine, Self.create))

        run.timing.elapse(.seconds(40))
        await waitUntil(timeout: .seconds(30)) { run.checks == 1 && run.handler.check == nil }
        await run.settle(2)

        #expect(run.agent.givenUp + run.agent.givenUpAsDead == 0)

        // It is late once it had its time awake.
        for _ in 0..<24 {
            run.timing.elapse(.milliseconds(1250))
            await waitUntil(timeout: .seconds(30)) { run.timing.waiting == (run.said.contains(.stayedConnected(Self.machine)) ? 1 : 2) }
        }

        #expect(run.agent.givenUp == 0)

        run.timing.elapse(.milliseconds(1250))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.agent.givenUp == 1)
        #expect(run.said.last == .unreachable(Self.machine, .noReply))
    }

    /// Time in which the Mac falls asleep as somebody reads the clock: nothing that reads
    /// it twice may take what lies between for time awake.
    private final class SleepingAtAReading: RetryTiming {
        var onWake: () -> Void = {}

        let awake = FakeRetryTiming()

        /// How many readings are left until the Mac sleeps, or `nil` for none.
        var readingsLeft: Int?

        var now: ContinuousClock.Instant {
            if let left = readingsLeft {
                readingsLeft = left > 1 ? left - 1 : nil

                if left == 1 {
                    awake.elapse(.seconds(20))
                }
            }

            return awake.now
        }

        func sleep(for wait: Duration) async throws {
            try await awake.sleep(for: wait)
        }
    }

    /// The Mac sleeps with a `ping` on its way, at any moment of what the handler does:
    /// between any two readings of the clock. The `ping` is never late for it.
    @Test(arguments: 1...6)
    func aPingIsNotLateWhereverTheSleepFalls(reading: Int) async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let timing = SleepingAtAReading()
        let handler = CatalogHandler(agent: agent, build: .tests, times: .listedMachine, timing: timing, machine: Self.machine)
        var actions: [CatalogAction] = []

        handler.onAction = { actions.append($0) }
        agent.answersPings = false
        handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { timing.awake.waiting == 2 }

        // Quiet for five seconds, and then a `ping` that is not answered. It is not late yet
        // at the last of the readings, a turn having one at least.
        for _ in 0..<5 {
            timing.awake.elapse(.milliseconds(1250))
            await waitUntil(timeout: .seconds(30)) { timing.awake.waiting == 2 }
        }

        #expect(agent.sent == [.ping(id: CatalogHandler.pingID)])

        agent.answersPings = true
        timing.readingsLeft = reading

        for _ in 0..<12 {
            timing.awake.elapse(.milliseconds(1250))
            try? await Task.sleep(for: .milliseconds(10))
        }

        #expect(timing.readingsLeft == nil)
        #expect(agent.connects == 1)
        #expect(agent.givenUp + agent.givenUpAsDead == 0)
        #expect(!actions.contains(.suspected(Self.machine)))

        handler.stop()
    }

    // MARK: Noticing the sleep

    /// The notice of the wake comes before any wait went on: the look begins at once.
    @Test func theNoticeAloneHasTheConnectionLookedAt() async {
        let run = Run()

        await run.connect()
        run.handler.wake()

        #expect(run.checks == 1)

        await waitUntil(timeout: .seconds(30)) { run.handler.check == nil }

        #expect(run.said == [.reached(Self.machine, isSameConnection: true)])

        run.handler.stop()
    }

    /// Whichever comes first begins the look, and the other does not begin it anew.
    @Test(arguments: [true, false])
    func theNoticeAndTheWaitThatOversleptAreOneLook(noticeFirst: Bool) async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()

        if noticeFirst {
            // The time went on in the sleep, and the wait that is over is not resumed yet.
            run.timing.elapse(.seconds(600))
            run.handler.wake()
        } else {
            run.timing.elapse(.seconds(600))
            await waitUntil(timeout: .seconds(30)) { run.checks == 1 }
            run.handler.wake()
        }

        // The heartbeat's wait and the look's.
        await run.settle(2)

        #expect(run.checks == 1)

        // Neither has the answer waited for longer than its time.
        run.timing.elapse(.seconds(1))
        await waitUntil(timeout: .seconds(30)) { run.said.contains(.suspected(Self.machine)) }
        run.handler.wake()
        await run.settle(2)
        run.timing.elapse(.seconds(2))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.checks == 1)
        #expect(run.agent.givenUpAsDead == 1)
    }

    /// The Mac sleeps again in the middle of a look: the look begins anew, as its answer
    /// had no chance to come.
    @Test func aSleepDuringALookBeginsItAnew() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()
        run.handler.wake()
        await run.settle(3)

        run.timing.elapse(.seconds(60))
        await waitUntil(timeout: .seconds(30)) { run.checks == 2 }

        #expect(run.agent.givenUpAsDead == 0)
        #expect(!run.said.contains(.suspected(Self.machine)))

        run.handler.stop()
    }

    // MARK: What the look comes to

    /// Nothing for a second, and then the answer: suspected, and taken back.
    @Test func anAnswerAfterASecondTakesTheSuspicionBack() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()
        run.handler.wake()
        await run.settle(3)

        run.timing.elapse(.milliseconds(900))

        #expect(run.said == [])

        run.timing.elapse(.milliseconds(100))
        await waitUntil(timeout: .seconds(30)) { run.said == [.suspected(Self.machine)] }

        run.agent.reply(.done(id: run.agent.sent.last?.id ?? 0, revision: 3))
        await waitUntil(timeout: .seconds(30)) { run.said.count == 2 }

        #expect(run.said == [.suspected(Self.machine), .reached(Self.machine, isSameConnection: true)])
        #expect(run.handler.check == nil)
        #expect(run.agent.givenUpAsDead == 0)

        run.handler.stop()
    }

    /// Nothing at all: given up as dead after three seconds, as one that did not answer.
    @Test func noAnswerForThreeSecondsGivesTheConnectionUpAsDead() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()
        run.handler.wake()
        await run.settle(3)
        run.timing.elapse(.seconds(1))
        await waitUntil(timeout: .seconds(30)) { run.said.count == 1 }
        await run.settle(3)
        run.timing.elapse(.milliseconds(1900))
        await run.settle(3)

        #expect(run.agent.givenUpAsDead == 0)

        run.timing.elapse(.milliseconds(100))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.said == [.suspected(Self.machine), .unreachable(Self.machine, .noReply)])
        #expect(run.agent.givenUpAsDead == 1)
        #expect(run.agent.givenUp == 0)
    }

    /// A line that is not the look's answer may have waited on this Mac since before the
    /// sleep: it takes a suspicion back, and the answer is waited for all the same.
    @Test func anotherLineTakesASuspicionBackAndDoesNotEndTheLook() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()
        run.handler.wake()
        await run.settle(3)
        run.timing.elapse(.seconds(1))
        await waitUntil(timeout: .seconds(30)) { run.said.count == 1 }

        run.agent.tell(.status([:], windows: [:]))
        await waitUntil(timeout: .seconds(30)) { run.said.contains(.reached(Self.machine, isSameConnection: true)) }
        await run.settle(3)

        #expect(run.handler.check != nil)
        #expect(run.checks == 1)

        run.timing.elapse(.seconds(1))
        await waitUntil(timeout: .seconds(30)) { run.said.count { $0 == .suspected(Self.machine) } == 2 }
        await run.settle(3)
        run.timing.elapse(.seconds(2))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.agent.givenUpAsDead == 1)
    }

    /// The agent hangs on what it was asked, and tells its events all the same: the look does
    /// not go on for ever, which would keep the request from ever being late. After a
    /// minute the connection is given up, to be proven, as it is there.
    @Test func linesWithoutTheAnswerDoNotKeepALookOpenForEver() async {
        let run = Run()

        run.agent.answersPings = false
        run.agent.answersChanges = false
        await run.connect()
        run.handler.execute(.send(Self.machine, Self.create))
        run.handler.wake()
        await run.settle(3)

        let step = Duration.milliseconds(900)
        var passed = Duration.zero

        while run.handler.isConnecting, passed < .seconds(90) {
            let told = run.actions.count

            run.timing.elapse(step)
            passed += step
            run.agent.tell(.status([:], windows: [:]))
            await waitUntil(timeout: .seconds(30)) { run.actions.count > told }

            // Given up, or its answer waited for anew.
            await waitUntil(timeout: .seconds(30)) { run.timing.waiting >= 2 || !run.handler.isConnecting }

            if passed <= .seconds(60) {
                #expect(!run.handler.gaveUp)
            } else {
                await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }
            }
        }

        #expect(!run.handler.isConnecting)
        #expect(run.checks == 1)
        #expect(run.agent.givenUp == 1)
        #expect(run.agent.givenUpAsDead == 0)
        #expect(run.said.contains(.suspected(Self.machine)))
        #expect(run.said.last == .unreachable(Self.machine, .noReply))
    }

    /// The connection ends by itself while it is looked at: nothing waits any more.
    @Test func aConnectionThatEndsDuringALookIsReportedAsItEnded() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()
        run.handler.wake()
        await run.settle(3)
        run.agent.end(.notReached("Broken pipe"))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }
        await run.settle(0)

        #expect(run.said == [.unreachable(Self.machine, .notReached("Broken pipe"))])
        #expect(run.agent.givenUpAsDead == 0)
    }

    /// An agent that is silent on a Mac that is awake: given up as ever, to be proven, and
    /// its tabs told first.
    @Test func silenceWithoutASleepIsASuspicionToo() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()

        for _ in 0..<14 where run.handler.isConnecting {
            run.timing.elapse(.milliseconds(1250))
            await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 2 || !run.handler.isConnecting }
        }

        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.said == [.suspected(Self.machine), .unreachable(Self.machine, .noReply)])
        #expect(run.agent.givenUp == 1)
        #expect(run.agent.givenUpAsDead == 0)
        #expect(run.checks == 0)
    }

    /// An app that stood still for a moment, on a Mac that did not sleep, while the agent is
    /// busy with what it was asked, as it answers one request at a time: the connection
    /// is proven, as the tabs that ride it may be well. Told of a wake, it is dead.
    @Test(arguments: [true, false])
    func aBusyAgentIsInDoubtOnlyUnlessTheMacSlept(isTold: Bool) async {
        let run = Run()

        run.agent.answersPings = false
        run.agent.answersChanges = false
        await run.connect()
        run.handler.execute(.send(Self.machine, Self.create))
        run.timing.elapse(.seconds(10))
        await waitUntil(timeout: .seconds(30)) { run.checks == 1 }
        await run.settle(3)

        if isTold {
            run.handler.wake()
        }

        run.timing.elapse(.seconds(1))
        await waitUntil(timeout: .seconds(30)) { run.said == [.suspected(Self.machine)] }
        await run.settle(3)
        run.timing.elapse(.seconds(2))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.agent.givenUpAsDead == (isTold ? 1 : 0))
        #expect(run.agent.givenUp == (isTold ? 0 : 1))
        #expect(run.said.last == .unreachable(Self.machine, .noReply))
    }

    // MARK: Awake, with nothing happening

    /// The settings a window tells an agent have an id below 1, as the handler's own
    /// `ping`s, and are none of those: their answer is the window's, and they do not wait
    /// for one for ever, which would give a good connection up after half a minute.
    @Test(arguments: [machine, .thisMac])
    func settingsThatWereAnsweredGiveNothingUp(on machine: CatalogMachine) async {
        let run = Run(machine == .thisMac ? CatalogHandler.Times() : .listedMachine, of: machine)
        let settings = MachineCatalog.settings(CatalogSettings(shellIntegration: "none"))
        let answer = CatalogReply.done(id: MachineCatalog.settingsID, revision: 3)

        run.agent.answersChanges = false
        await run.connect()
        run.handler.execute(.send(machine, settings))
        run.agent.reply(answer)
        await waitUntil(timeout: .seconds(30)) { run.actions.contains(.replied(machine, answer)) }

        #expect(run.handler.sentAt.isEmpty)

        for _ in 0..<40 {
            run.timing.elapse(.milliseconds(1250))
            await run.settle(2)
        }

        #expect(run.agent.connects == 1)
        #expect(run.agent.givenUp + run.agent.givenUpAsDead == 0)
        #expect(run.said == [.replied(machine, answer)])
        #expect(machine == .thisMac ? run.pings == 0 : run.pings > 5)

        run.handler.stop()
    }

    /// Nor does their answer, which may have waited since before the sleep, end a look.
    @Test func anAnswerToSettingsDoesNotEndALook() async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()
        run.handler.wake()
        run.agent.reply(.done(id: MachineCatalog.settingsID, revision: 3))
        await waitUntil(timeout: .seconds(30)) { !run.said.isEmpty }

        #expect(run.said == [.replied(Self.machine, .done(id: MachineCatalog.settingsID, revision: 3))])
        #expect(run.handler.check != nil)

        run.handler.stop()
    }

    // MARK: Reconnecting while the connection may be dead

    /// Where a connection is as its handler is stopped.
    enum Stage: CaseIterable {
        case good
        case lookedAt
        case suspected
        case beingProven
        case proven
    }

    /// The handler goes as the person reconnects, and nobody is left who would find out:
    /// the connection is replaced, whether it is looked at and not suspected yet,
    /// suspected, or given up and being proven. A good one is let be.
    @Test(arguments: Stage.allCases)
    func aHandlerThatIsStoppedHasAConnectionThatMayBeDeadReplaced(stage: Stage) async {
        let run = Run()

        run.agent.answersPings = false
        await run.connect()

        switch stage {
        case .good:
            break

        case .lookedAt, .suspected:
            run.handler.wake()
            await run.settle(3)

            if stage == .suspected {
                run.timing.elapse(.seconds(1))
                await waitUntil(timeout: .seconds(30)) { run.said == [.suspected(Self.machine)] }
            }

        case .beingProven, .proven:
            for _ in 0..<14 where run.handler.isConnecting {
                run.timing.elapse(.milliseconds(1250))
                await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 2 || !run.handler.isConnecting }
            }

            await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

            run.agent.waitsToConnect = stage == .beingProven
            run.agent.waitsForHello = true
            run.agent.reaches = true
            run.handler.execute(.connect(Self.machine))
            await waitUntil(timeout: .seconds(30)) { run.agent.connects == 2 }

            if stage == .proven {
                await waitUntil(timeout: .seconds(30)) { run.said.last == .reached(Self.machine, isSameConnection: true) }
            }
        }

        run.handler.stop()

        #expect(run.agent.givenUpAsDead == ([.good, .proven].contains(stage) ? 0 : 1))

        run.agent.waitsForHello = false
        run.agent.letConnect()
        run.agent.letAnswer()
    }

    // MARK: A try under way

    /// It hangs on what the sleep took away, whatever it waits for: it is made anew.
    @Test func aTryFromBeforeTheSleepIsMadeAnew() async {
        let run = Run()

        run.agent.waitsToConnect = true
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.agent.connects == 1 }

        run.timing.elapse(.seconds(600))
        run.handler.wake()
        await waitUntil(timeout: .seconds(30)) { run.agent.connects == 2 }

        #expect(run.agent.givenUpAsDead == 1)

        // Both are let go on: only the second counts.
        run.agent.letConnect()
        await run.settle(2)

        #expect(run.actions == [.connected(Self.machine, seed: run.handler.seed, build: .tests)])
        #expect(run.handler.isConnecting)
        #expect(run.handler.isFollowing)

        run.handler.stop()
    }

    /// One that was begun after the wake, before its notice came, goes on.
    @Test func aTryFromAfterTheSleepGoesOn() async {
        let run = Run()

        run.agent.waitsToConnect = true
        run.timing.elapse(.seconds(600))
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.agent.connects == 1 }
        run.timing.elapse(.seconds(1))
        run.handler.wake()

        #expect(run.agent.givenUpAsDead == 0)

        run.agent.letConnect()
        await run.settle(2)

        #expect(run.agent.connects == 1)

        run.handler.stop()
    }

    // MARK: An agent that hangs on a machine that is there

    /// Over the connection from before, which was proven, its tabs go on before the agent
    /// says a word.
    @Test func aMachineReachedOverTheSameConnectionIsSaidAtOnce() async {
        let run = Run()

        run.agent.reaches = true
        run.agent.waitsForHello = true
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }

        #expect(run.actions == [.reached(Self.machine, isSameConnection: true)])

        run.handler.stop()
        run.agent.letAnswer()
    }

    /// Over a new one its agent is waited for, whose catalog may be another by now, and
    /// only one that says nothing in its time is gone without.
    @Test(arguments: [true, false])
    func aMachineReachedOverANewConnectionIsSaidWhenItsAgentHangs(hangs: Bool) async {
        let run = Run()

        run.agent.reaches = false
        run.agent.waitsForHello = true
        run.handler.execute(.connect(Self.machine))
        await run.settle(1)

        if !hangs {
            run.agent.letAnswer()
            await run.settle(2)
        }

        run.timing.elapse(.seconds(3))

        if hangs {
            await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }
        } else {
            await run.settle(2)
        }

        #expect(run.said == (hangs ? [.reached(Self.machine, isSameConnection: false)] : []))

        run.handler.stop()
        run.agent.letAnswer()
    }

    // MARK: Who does none of it

    /// An app that asks for no look, as the phone's, whose network changed: the next
    /// `ping` is sent at the next turn, and nothing else is new. A wait that overslept
    /// is judged as ever, no tab is told of a suspicion, and no way of a reached one.
    @Test func timesWithoutALookChangeNothing() async {
        let run = Run(.remoteMachine)

        run.agent.answersPings = false
        run.agent.reaches = true
        await run.connect()
        run.handler.wake()

        #expect(run.agent.sent == [])

        run.timing.elapse(.milliseconds(1250))
        await waitUntil(timeout: .seconds(30)) { run.pings == 1 }
        await run.settle(2)
        run.timing.elapse(.seconds(11))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.said == [.unreachable(Self.machine, .noReply)])
        #expect(run.checks == 0)
        #expect(run.agent.givenUp == 1)
        #expect(run.agent.givenUpAsDead == 0)
    }

    /// And a try under way goes on.
    @Test func timesWithoutALookLeaveATryAlone() async {
        let run = Run(.remoteMachine)

        run.agent.waitsToConnect = true
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.agent.connects == 1 }
        run.timing.elapse(.seconds(600))
        run.handler.wake()

        #expect(run.agent.givenUpAsDead == 0)

        run.agent.letConnect()
        await run.settle(2)

        #expect(run.agent.connects == 1)

        run.handler.stop()
    }

    /// This Mac's agent is on this Mac: no `ping`, and no wake reaches it.
    @Test func thisMacsAgentIsLeftAlone() async {
        let run = Run(CatalogHandler.Times(), of: .thisMac)

        await run.connect()
        run.timing.elapse(.seconds(20))
        await run.settle(2)

        #expect(run.agent.sent == [])
        #expect(run.said == [])

        run.handler.stop()
    }
}
