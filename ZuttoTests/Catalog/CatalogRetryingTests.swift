//
//  CatalogRetryingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The one driver of what the window tries again later, on a fake clock and wake: a
/// machine's agent once its wait is over or at once on a wake, and a tab a moment
/// later.
@MainActor
struct CatalogRetryingTests {
    private static let work = CatalogMachine.machine("Work")
    private static let home = CatalogMachine.machine("Home")

    private final class Run {
        let timing = FakeRetryTiming()
        let retrying: CatalogRetrying
        var actions: [CatalogAction] = []

        init() {
            retrying = CatalogRetrying(timing: timing)
            retrying.onAction = { [unowned self] in actions.append($0) }
        }
    }

    @Test func aMachineIsDueOnceItsWaitIsOver() async {
        let run = Run()

        run.retrying.retry(Self.work, after: .seconds(8))
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 1 }

        #expect(run.timing.waits == [.seconds(8)])
        #expect(run.actions.isEmpty)
        #expect(run.retrying.isWaiting(for: Self.work))

        run.timing.elapse(.seconds(7))
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions.isEmpty)

        run.timing.elapse(.seconds(1))
        await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }

        #expect(run.actions == [.retryDue(Self.work)])
        #expect(!run.retrying.isWaiting(for: Self.work))
    }

    /// A later wait for the same machine takes the place of the one under way.
    @Test func aLaterWaitTakesThePlaceOfTheOneBefore() async {
        let run = Run()

        run.retrying.retry(Self.work, after: .seconds(1))
        run.retrying.retry(Self.work, after: .seconds(2))
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 1 }

        run.timing.elapse(.seconds(2))
        await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions == [.retryDue(Self.work)])
    }

    @Test func aMachineEndedIsNotTriedAgain() async {
        let run = Run()

        run.retrying.retry(Self.work, after: .seconds(1))
        run.retrying.cancel(Self.work)
        run.timing.elapse(.seconds(1))
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions.isEmpty)
    }

    @Test func aTabIsDueToAttachAgainAfterItsWait() async {
        let run = Run()

        run.retrying.reattachLater(tabID(1, 2), after: .milliseconds(250))
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 1 }

        run.timing.elapse(.milliseconds(250))
        await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }

        #expect(run.timing.waits == [.milliseconds(250)])
        #expect(run.retrying.reattachingCount == 0)
        #expect(run.actions == [.reattachDue(tabID(1, 2))])
    }

    /// A wait whose task is given up ends at once: nothing is left waiting.
    @Test func aWaitGivenUpEndsAtOnce() async {
        let run = Run()

        run.retrying.retry(Self.work, after: .seconds(120))
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 1 }

        run.retrying.cancel(Self.work)
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 0 }

        #expect(run.actions.isEmpty)
    }

    /// A wake tries every Mac at once, one waited for and one connected, and asks a
    /// connection that looks open at once whether it still is.
    @Test func aWakeTriesEveryMacAndPingsAConnectionAtOnce() async {
        let timing = FakeRetryTiming()
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let handlers = CatalogHandlers(agent: FakeAgentChannel(), remoteAgent: { _ in agent }, build: .tests, timing: timing)
        var actions: [CatalogAction] = []
        let work = RemoteMachine.sampleMac()

        handlers.onAction = { actions.append($0) }
        handlers.execute(.connect(Self.work), machine: work)
        await waitUntil(timeout: .seconds(30)) { agent.isConnected }

        handlers.execute(.retryLater(Self.work, after: .seconds(64)), machine: work)
        timing.wake()

        #expect(actions.last == .woke(Self.work))
        #expect(!handlers.retrying.isWaiting(for: Self.work))

        // The heartbeat's next look sends a `ping` at once.
        timing.elapse(.seconds(2))
        await waitUntil(timeout: .seconds(30)) { agent.sent.contains(.ping(id: CatalogHandler.pingID)) }

        handlers.execute(.disconnect(Self.work), machine: work)
    }

    /// Connecting a machine gives up its wait: a later end is the reducer's anew.
    @Test func connectingGivesUpTheMachinesWait() {
        let handlers = CatalogHandlers(agent: FakeAgentChannel(), remoteAgent: { _ in FakeAgentChannel() }, build: .tests, timing: FakeRetryTiming())
        let work = RemoteMachine.sampleMac()

        handlers.execute(.retryLater(Self.work, after: .seconds(8)), machine: work)
        handlers.execute(.connect(Self.work), machine: work)

        #expect(!handlers.retrying.isWaiting(for: Self.work))

        handlers.execute(.disconnect(Self.work), machine: work)
    }
}
