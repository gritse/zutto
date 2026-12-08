//
//  CatalogRetryingTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The one driver of what the window tries again later, on a fake clock and wake: a
/// machine's agent once its wait is over or at once on a wake, and a tab a moment
/// later.
@MainActor
struct CatalogRetryingTests {
    private static let work = CatalogMachine.mac("Work")
    private static let home = CatalogMachine.mac("Home")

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

        run.timing.elapse()
        await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }

        #expect(run.actions == [.retryDue(Self.work)])
        #expect(!run.retrying.isWaiting(for: Self.work))
    }

    /// A later wait for the same machine takes the place of the one under way.
    @Test func aLaterWaitTakesThePlaceOfTheOneBefore() async {
        let run = Run()

        run.retrying.retry(Self.work, after: .seconds(1))
        run.retrying.retry(Self.work, after: .seconds(2))
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 2 }

        run.timing.elapse()
        await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions == [.retryDue(Self.work)])
    }

    @Test func aWakeTriesEveryMachineWaitedForAtOnce() async {
        let run = Run()

        run.retrying.retry(Self.work, after: .seconds(120))
        run.retrying.retry(Self.home, after: .seconds(64))
        run.timing.wake()

        #expect(run.actions == [.woke(Self.home), .woke(Self.work)])
        #expect(!run.retrying.isWaiting(for: Self.work))

        // The waits given up end nothing.
        run.timing.elapse()
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions.count == 2)
    }

    @Test func aWakeWithNothingWaitedForDoesNothing() {
        let run = Run()

        run.timing.wake()

        #expect(run.actions.isEmpty)
    }

    @Test func aMachineEndedIsNotTriedAgain() async {
        let run = Run()

        run.retrying.retry(Self.work, after: .seconds(1))
        run.retrying.cancel(Self.work)
        run.timing.elapse()
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions.isEmpty)
    }

    @Test func aTabIsDueToAttachAgainAfterItsWait() async {
        let run = Run()

        run.retrying.reattachLater(tabID(1, 2), after: .milliseconds(250))
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 1 }

        run.timing.elapse()
        await waitUntil(timeout: .seconds(30)) { !run.actions.isEmpty }

        #expect(run.timing.waits == [.milliseconds(250)])
        #expect(run.actions == [.reattachDue(tabID(1, 2))])
    }
}
