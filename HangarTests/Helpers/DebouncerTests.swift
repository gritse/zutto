//
//  DebouncerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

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
}
