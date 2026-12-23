//
//  DebouncerTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// These tests wait for real time to pass, a few milliseconds at a time. They assert what
/// ran, not how long it took, and wait far longer than the delay before they look.
@MainActor
struct DebouncerTests {
    private static let delay = Duration.milliseconds(20)
    private static let longEnough = Duration.milliseconds(300)

    @Test func workRunsAfterTheDelay() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay)
        var runs = 0

        debouncer.schedule("a") { runs += 1 }

        #expect(runs == 0)

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 1)
    }

    @Test func burstForOneKeyEndsInOneRunOfTheLastRequest() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay)
        var ran: [Int] = []

        for request in 1...5 {
            debouncer.schedule("a") { ran.append(request) }
        }

        try await Task.sleep(for: Self.longEnough)

        #expect(ran == [5])
    }

    @Test func keysDoNotReplaceEachOther() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay)
        var ran: Set<String> = []

        debouncer.schedule("a") { ran.insert("a") }
        debouncer.schedule("b") { ran.insert("b") }

        try await Task.sleep(for: Self.longEnough)

        #expect(ran == ["a", "b"])
    }

    @Test func cancelledWorkDoesNotRun() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay)
        var runs = 0

        debouncer.schedule("a") { runs += 1 }
        debouncer.cancel("a")

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 0)
    }

    @Test func keyCanBeScheduledAgainAfterItRan() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay)
        var runs = 0

        debouncer.schedule("a") { runs += 1 }
        try await Task.sleep(for: Self.longEnough)

        debouncer.schedule("a") { runs += 1 }
        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 2)
    }

    // MARK: Longest wait

    @Test func burstThatDoesNotEndStillRunsWithinTheLongestWait() async throws {
        let debouncer = Debouncer<String>(delay: .milliseconds(200), maxDelay: .milliseconds(400))
        var ran: [Int] = []

        // Requests far closer together than the delay, for far longer than the longest wait.
        for request in 1...60 {
            debouncer.schedule("a") { ran.append(request) }

            try await Task.sleep(for: .milliseconds(20))
        }

        let ranDuringTheBurst = ran

        try await Task.sleep(for: .seconds(1))

        // The longest wait let something run before the requests stopped, and the last
        // request ran in the end, whether or not the longest wait cut its delay short.
        #expect(!ranDuringTheBurst.isEmpty)
        #expect(ran.last == 60)
    }

    @Test func singleRequestWithALongestWaitRunsOnceAfterTheDelay() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay, maxDelay: .seconds(60))
        var runs = 0

        debouncer.schedule("a") { runs += 1 }

        #expect(runs == 0)

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 1)
    }

    @Test func cancelledWorkWithALongestWaitDoesNotRun() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay, maxDelay: Self.delay)
        var runs = 0

        debouncer.schedule("a") { runs += 1 }
        debouncer.cancel("a")

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 0)
    }

    @Test func keyIsScheduledUntilItsWorkRuns() async throws {
        let debouncer = Debouncer<String>(delay: Self.delay)

        debouncer.schedule("a") {}

        #expect(debouncer.isScheduled("a"))
        #expect(!debouncer.isScheduled("b"))

        try await Task.sleep(for: Self.longEnough)

        #expect(!debouncer.isScheduled("a"))
    }

    @Test func cancelledKeyIsNotScheduled() {
        let debouncer = Debouncer<String>(delay: Self.delay)

        debouncer.schedule("a") {}
        debouncer.cancel("a")

        #expect(!debouncer.isScheduled("a"))
    }

    // MARK: A wait whose sleep ended and that has not gone on yet

    /// Brings the wait for "a" to the moment these tests are about: its sleep is
    /// over, and it has not gone on yet. The wait's task first has to begin its
    /// sleep, which it can only once the test lets go of the main actor, so the test
    /// yields; then it holds the main actor for far longer than the delay, as a busy
    /// app does, while the sleep ends. The hold is kept short, as every other test on
    /// the main actor waits through it too.
    ///
    /// - Returns: Whether the wait was brought there. On a main actor that is busy
    ///   with other tests the yields can take longer than the delay: the wait has
    ///   then run its work already, and the test tries once more.
    private static func sleepEndsBeforeTheWaitGoesOn(in debouncer: Debouncer<String>) async -> Bool {
        for _ in 1...5 {
            await Task.yield()
        }

        guard debouncer.isScheduled("a") else {
            return false
        }

        holdTheMainActor()

        return true
    }

    private static func holdTheMainActor() {
        Thread.sleep(forTimeInterval: 0.06)
    }

    private static let tries = 50

    @Test func workCancelledAfterItsSleepEndedDoesNotRun() async {
        for _ in 1...Self.tries {
            let debouncer = Debouncer<String>(delay: Self.delay)
            var runs = 0

            debouncer.schedule("a") { runs += 1 }

            let wasThere = await Self.sleepEndsBeforeTheWaitGoesOn(in: debouncer)

            debouncer.cancel("a")

            await waitUntil { debouncer.isIdle }

            guard wasThere else {
                continue
            }

            #expect(debouncer.isIdle)
            #expect(runs == 0)

            return
        }

        Issue.record("The main actor was never free long enough to bring a wait to that moment.")
    }

    /// The older wait neither runs its work nor takes the newer one off the list.
    @Test func requestMadeAfterTheSleepOfTheOneBeforeEndedTakesItsPlace() async {
        for _ in 1...Self.tries {
            let debouncer = Debouncer<String>(delay: Self.delay)
            var ran: [Int] = []

            debouncer.schedule("a") { ran.append(1) }

            let wasThere = await Self.sleepEndsBeforeTheWaitGoesOn(in: debouncer)

            debouncer.schedule("a") { ran.append(2) }

            // The older wait goes on first, and finds that the key's wait is not its
            // own: the newer one is still on the list, unless it ran already.
            await Task.yield()

            let olderRan = ran.contains(1)
            let newerIsKept = debouncer.isScheduled("a") || ran.contains(2)

            await waitUntil { debouncer.isIdle }

            guard wasThere else {
                continue
            }

            #expect(!olderRan)
            #expect(newerIsKept)
            #expect(debouncer.isIdle)
            #expect(ran == [2])

            return
        }

        Issue.record("The main actor was never free long enough to bring a wait to that moment.")
    }

    // MARK: Nothing on its way

    /// Whoever waits until nothing is on its way has to know that nothing can run
    /// any more: a wait counts until its work ran, and one that was cancelled until
    /// it has itself come to its end, not merely until it was taken off the list.
    @Test func debouncerIsIdleOnlyOnceEveryWaitHasComeToItsEnd() async {
        let debouncer = Debouncer<Int>(delay: .milliseconds(20))
        var ran = 0

        #expect(debouncer.isIdle)

        debouncer.schedule(1) { ran += 1 }
        debouncer.schedule(2) { ran += 1 }
        debouncer.cancel(2)

        // The cancelled wait is off the list, and has not found that out yet.
        #expect(!debouncer.isScheduled(2))
        #expect(!debouncer.isIdle)

        await waitUntil { debouncer.isIdle }

        #expect(debouncer.isIdle)
        #expect(ran == 1)
    }

    @Test func workOfAWaitHasRunByTheTimeTheDebouncerIsIdle() async {
        let debouncer = Debouncer<Int>(delay: .milliseconds(20))
        var ran: [Int] = []

        debouncer.schedule(1) { ran.append(1) }
        debouncer.schedule(1) { ran.append(2) }

        await waitUntil { debouncer.isIdle }

        #expect(ran == [2])
    }
}
