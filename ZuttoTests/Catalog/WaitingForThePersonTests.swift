//
//  WaitingForThePersonTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A way to a machine that waits for the person (`SessionLaunchError.needsThePerson`,
/// `CatalogTrouble.needsThePerson`), which only an app that keeps such a question for
/// the person says, never the Mac's `ssh`: every place of the library that has to
/// know it, that nothing tries it again by itself, that the person's own try does,
/// and what the Mac would say of it.
@MainActor
struct WaitingForThePersonTests {
    private static let work = CatalogMachine.machine("Work")
    private static let workspace = CatalogSamples.workspaceID
    private static let other = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"
    private static let reason = "the host key is not confirmed"
    private static let trouble = CatalogTrouble.needsThePerson(reason)
    private static let failure = SessionLaunchError.needsThePerson(reason: reason)
    private static let hello = Array(LinkSSH.agentHello().utf8) + [UInt8(ascii: "\n")]

    /// The machine's catalog, followed and ready, with a change on its way.
    private static func following() -> CatalogState {
        var known = MachineCatalog(phase: .ready, mirror: CatalogSamples.catalog(revision: 4))

        known.pending = [1: .create(id: 1, session: other, in: workspace)]
        known.asked = 2
        known.build = .tests

        return CatalogState(machines: [work: known])
    }

    /// The machine's catalog as it is while its way waits for the person.
    private static func waiting() -> CatalogState {
        var catalog = following()

        catalog.machines[work]?.phase = .unreachable(trouble)
        catalog.machines[work]?.pending = [:]

        return catalog
    }

    // MARK: The library's switches

    @Test func itIsNeverTriedAgainByItself() {
        #expect(CatalogRetry(after: Self.trouble, on: Self.work) == .never)
        #expect(CatalogRetry(after: Self.trouble, on: .thisMac) == .never)
    }

    /// The machine counts as not reached: its tabs' connections ride the same way.
    @Test func theMachineCountsAsNotReached() {
        #expect(Self.trouble.saysTheMachineIsNotReached)
        #expect(!Self.trouble.saysTheMachineIsReached)
        #expect(!Self.trouble.asksForAnUpdateThere)
        #expect(!MachineCatalog(phase: .unreachable(Self.trouble)).isMachineReached)
    }

    /// Only the machine not reached and the way that waits say that the machine is
    /// not there: every other trouble leaves it open or says that it was reached.
    @Test(arguments: [
        CatalogTrouble.notListening(""), .noAnswer, .unreadable, .refused(status: 64, message: ""), .connectionEnded, .noReply,
        .notInstalled, .agentNotRunning, .otherVersion, .olderVersion, .handingOver, .linkFailed(status: 1, said: ""),
        .programNotFound, .tooOld, .agentNotStarted(said: ""),
    ])
    func noOtherTroubleSaysThatTheMachineIsNotReached(trouble: CatalogTrouble) {
        #expect(!trouble.saysTheMachineIsNotReached)
    }

    /// It is about reaching another machine, which trying again can help with, and
    /// its words for the log are the reason as it was made, with nothing added that
    /// names a machine.
    @Test func theSessionsErrorIsAboutAnotherMachineAndWordedForTheLog() {
        #expect(Self.failure.isAboutAnotherMachine)
        #expect(Self.failure.message == "the way to the machine waits for the person: the host key is not confirmed")
        #expect(SessionLaunchError.needsThePerson(reason: "").message == "the way to the machine waits for the person")
    }

    /// A tab that could not reach its session for it can be tried again, and its
    /// session is not known to be gone.
    @Test func aTabThatWaitsForItCanBeTriedAgainAndItsSessionIsNotGone() {
        let loss = SessionLoss.couldNotReach(Self.failure)

        #expect(loss.canBeTriedAgain)
        #expect(loss.leavesASessionNobodyCanSpeakTo)
        #expect(!loss.saysTheSessionIsGone)
        #expect(SessionClient.isSomethingWrong(loss))
    }

    // MARK: The reducer

    /// No wait is asked for, what was asked is given up at once, and the machine's
    /// tabs are taken for lost.
    @Test func theReducerAsksForNoNextTry() {
        var catalog = Self.following()

        expect(.unreachable(Self.work, Self.trouble), on: &catalog, changes: CatalogChanges(changed: Self.work, refused: [Self.other], notReached: Self.work)) {
            $0.machines[Self.work]?.phase = .unreachable(Self.trouble)
            $0.machines[Self.work]?.pending = [:]
        }
    }

    /// Neither a wait that ends late, nor a wake, nor a connection said to have
    /// stayed tries it.
    @Test func neitherADueTryNorAWakeTriesIt() {
        var catalog = Self.waiting()

        expect(.retryDue(Self.work), on: &catalog)
        expect(.woke(Self.work), on: &catalog)
        expect(.stayedConnected(Self.work), on: &catalog)
    }

    @Test func thePersonsTryConnects() {
        var catalog = Self.waiting()

        expect(.retry(Self.work), on: &catalog, changes: CatalogChanges(effects: [.connect(Self.work)], retried: true)) {
            $0.machines[Self.work]?.phase = .connecting
        }
    }

    // MARK: The channel to the machine's agent

    /// The way says at once that it waits: the channel says the same, with the
    /// reason as it was made, and runs nothing.
    @Test func aWayThatWaitsIsSaidAsThatAndRunsNothing() async {
        let machine = FakeMachineConnection()
        let channel = RemoteAgentChannel(name: "Work", kind: .linux, connection: machine, build: .tests)

        machine.failure = Self.failure

        await #expect(throws: Self.trouble) {
            _ = try await channel.connect()
        }

        #expect(machine.calls == [.whenOpen])
    }

    /// The same when the way finds out only as a program is to be run, and nothing
    /// is put in doubt for it.
    @Test func aWayThatWaitsWhenAProgramIsRunIsSaidAsThat() async {
        let machine = FakeMachineConnection()
        let channel = RemoteAgentChannel(name: "Work", kind: .mac, connection: machine, build: .tests)

        machine.runFailure = Self.failure

        await #expect(throws: Self.trouble) {
            _ = try await channel.connect()
        }

        #expect(machine.calls == [.whenOpen, .run(.connect(on: .mac, of: .tests))])
    }

    /// Every other failure of the way is a machine not reached, as before.
    @Test func everyOtherFailureOfTheWayIsAMachineNotReached() {
        #expect(RemoteAgentChannel.trouble(of: .hostNotReached(reason: "no route")) == .notReached("no route"))
        #expect(RemoteAgentChannel.trouble(of: .sessionsRefused) == .notReached(SessionLaunchError.sessionsRefused.message))
        #expect(RemoteAgentChannel.trouble(of: Self.failure) == Self.trouble)
    }

    // MARK: A handler with tries left

    /// A handler that has tries left, as this Mac's has and as an app may give its
    /// machines', stops at a way that waits for the person: it asks once, waits for
    /// nothing, and says why.
    @Test func aHandlerWithTriesLeftAsksAWayThatWaitsOnce() async {
        let agent = FakeAgentChannel(connections: [Self.trouble])
        let timing = FakeRetryTiming()
        var times = CatalogHandler.Times.remoteMachine

        times.tries = 5
        times.pause = .milliseconds(10)

        let handler = CatalogHandler(agent: agent, build: .tests, times: times, timing: timing, machine: Self.work)
        var actions: [CatalogAction] = []

        handler.onAction = { actions.append($0) }
        handler.execute(.connect(Self.work))
        await waitUntil(timeout: .seconds(30)) { !handler.isConnecting }

        #expect(actions == [.unreachable(Self.work, Self.trouble)])
        #expect(agent.connects == 1)
        #expect(timing.waits == [])
    }

    /// Any other trouble is tried as often as the handler has tries, as before.
    @Test func aHandlerWithTriesLeftTriesAnyOtherTroubleAgain() async {
        let agent = FakeAgentChannel(connections: [.notReached("Network is unreachable")])
        let timing = FakeRetryTiming()
        var times = CatalogHandler.Times.remoteMachine

        times.tries = 3
        times.pause = .milliseconds(10)

        let handler = CatalogHandler(agent: agent, build: .tests, times: times, timing: timing, machine: Self.work)
        var actions: [CatalogAction] = []

        handler.onAction = { actions.append($0) }
        handler.execute(.connect(Self.work))

        for _ in 0..<2 {
            await waitUntil(timeout: .seconds(30)) { timing.waiting == 1 }

            timing.elapse(.milliseconds(10))
        }

        await waitUntil(timeout: .seconds(30)) { !handler.isConnecting }

        #expect(actions == [.unreachable(Self.work, .notReached("Network is unreachable"))])
        #expect(agent.connects == 3)
    }

    // MARK: A tab

    /// A tab that attaches meanwhile is told the same, and nothing is run for it.
    @Test func aTabThatAttachesMeanwhileCouldNotReachItsSessionAndRunsNothing() async {
        let machine = FakeMachineConnection()

        machine.failure = Self.failure

        let client = SessionClient.attached(
            to: "/tmp/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91",
            named: "a test's session",
            on: .linux,
            through: machine,
            of: .tests,
            zutto: "a test's Zutto",
            takingBack: false,
            helloTimeout: .seconds(20)
        )

        await waitUntil(timeout: .seconds(20)) { client.loss != nil }

        #expect(client.loss == .couldNotReach(Self.failure))
        #expect(machine.calls == [.whenOpen])
    }

    // MARK: With the handlers and the driver of the retries

    /// What a store does with the catalogs' part, over a way to the machine that a
    /// test plays.
    @MainActor
    private final class Following {
        var catalog = CatalogState()
        let machine = FakeMachineConnection()
        let timing = FakeRetryTiming()
        let handlers: CatalogHandlers
        var reported: [CatalogAction] = []

        init() {
            handlers = CatalogHandlers(agent: nil, build: .tests, timing: timing)
            handlers.onAction = { [unowned self] action in
                reported.append(action)
                send(action)
            }
        }

        func send(_ action: CatalogAction) {
            execute(catalogReduce(catalog: &catalog, action: action).effects)
        }

        func begin() {
            execute(beginCatalog(of: WaitingForThePersonTests.work, in: &catalog))
        }

        private func execute(_ effects: [CatalogEffect]) {
            for effect in effects {
                handlers.execute(effect) {
                    RemoteAgentChannel(name: "Work", kind: .linux, connection: machine, build: .tests)
                }
            }
        }

        /// Ends the connection, as a machine that leaves the window has it ended.
        func stop() {
            execute([.disconnect(WaitingForThePersonTests.work)])
        }

        var phase: CatalogPhase? {
            catalog.machines[WaitingForThePersonTests.work]?.phase
        }
    }

    /// The way is asked once. However long the app stays and whatever wakes it,
    /// it is not asked again, until the person tries: then once more, and once the
    /// person saw to it, the machine's agent is connected to.
    @Test func theWayIsAskedOnceUntilThePersonTriesAgain() async {
        let run = Following()

        run.machine.failure = Self.failure
        run.machine.onRun = { program, _ in
            program.peer.send(Self.hello)
        }

        run.begin()
        await waitUntil(timeout: .seconds(30)) { run.phase == .unreachable(Self.trouble) }

        #expect(run.reported == [.unreachable(Self.work, Self.trouble)])
        #expect(run.machine.calls == [.whenOpen])
        #expect(!run.handlers.retrying.isWaiting(for: Self.work))
        #expect(run.timing.waiting == 0)

        run.timing.elapse(.seconds(3600))
        run.timing.wake()

        for _ in 0..<20 {
            await Task.yield()
        }

        try? await Task.sleep(for: .milliseconds(50))

        #expect(run.phase == .unreachable(Self.trouble))
        #expect(run.machine.calls == [.whenOpen])

        // The person tries, and nothing changed: asked once more, and no more.
        run.send(.retry(Self.work))
        await waitUntil(timeout: .seconds(30)) { run.phase == .unreachable(Self.trouble) }

        #expect(run.machine.calls == [.whenOpen, .whenOpen])

        // The person saw to it and tries again.
        run.machine.failure = nil
        run.send(.retry(Self.work))
        await waitUntil(timeout: .seconds(30)) { run.catalog.machines[Self.work]?.subscription != nil }

        #expect(run.machine.calls == [.whenOpen, .whenOpen, .whenOpen, .run(.connect(on: .linux, of: .tests))])
        #expect(run.phase == .connecting)

        // The connection is ended here, and the agent's program ends as one whose
        // input did.
        run.stop()
        run.machine.programs.first?.end(.exited(SessionExitStatus.done))
    }

    // MARK: What the Mac says, which never meets it

    @Test func theMacWordsItForAMachinesHeader() {
        #expect(Self.trouble.reason == "connecting to the machine needs you first (the host key is not confirmed)")
        #expect(CatalogTrouble.needsThePerson("").reason == "connecting to the machine needs you first")
        #expect(MachineRemark(Self.trouble) == .couldNotConnect)
    }

    @Test func theMacWordsItForATab() {
        #expect(SessionLoss.couldNotReach(Self.failure).message(onThisMac: false)
            == "This tab's session could not be reached: Connecting to the machine needs you first (the host key is not confirmed)."
            + " If it was running, it still is. Choose Reconnect Tab to try again.")
        #expect(SessionLoss.couldNotStart(.needsThePerson(reason: "")).message(onThisMac: false)
            == "This tab's session could not be started: Connecting to the machine needs you first. Choose Reconnect Tab to try again.")
    }
}
