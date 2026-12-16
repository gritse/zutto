//
//  ProcessEndLookTests.swift
//  ZuttoTests
//

import Dispatch
import Synchronization
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The look for a process's end where the system has no source for it (Linux),
/// played with a process that is gone when the test says so: it sees the end at its
/// usual pace by itself, soon after a hint, says it once on its queue, and nothing
/// once it was cancelled.
@MainActor
struct ProcessEndLookTests {
    /// How many times the end was said, on the main queue.
    private final class Ends: Sendable {
        private let count = Mutex(0)

        var said: Int {
            count.withLock { $0 }
        }

        func say() {
            dispatchPrecondition(condition: .onQueue(.main))
            count.withLock { $0 += 1 }
        }
    }

    @Test func endIsSeenByItselfAtTheUsualPaceAndSaidOnceOnTheQueue() async throws {
        let gone = Flag()
        let ends = Ends()
        let look = ProcessEndLook(pace: .init(usual: .milliseconds(50)), on: .main, isGone: { gone.isRaised }, then: ends.say)

        gone.raise()

        await waitUntil(timeout: .seconds(20)) { ends.said > 0 }

        // Nothing is waited for: it is that the end is not said again.
        try await Task.sleep(for: .milliseconds(300))

        #expect(ends.said == 1)

        look.cancel()
    }

    /// A process that is gone is seen soon after a hint, long before the usual look.
    @Test func hintHasTheEndSeenSoon() async throws {
        let gone = Flag()
        let ends = Ends()
        let look = ProcessEndLook(pace: .init(usual: .seconds(600), hinted: .milliseconds(10), hintLasts: .seconds(60)), on: .main, isGone: { gone.isRaised }, then: ends.say)

        // The first look, at once, found it running.
        try await Task.sleep(for: .milliseconds(100))

        gone.raise()
        look.hint()

        await waitUntil(timeout: .seconds(20)) { ends.said > 0 }

        #expect(ends.said == 1)

        look.cancel()
    }

    @Test func cancelledLookSaysNothing() async throws {
        let gone = Flag()
        let ends = Ends()
        let look = ProcessEndLook(pace: .init(usual: .milliseconds(10), hinted: .milliseconds(10)), on: .main, isGone: { gone.isRaised }, then: ends.say)

        look.cancel()
        gone.raise()
        look.hint()

        // Nothing is waited for: it is that nothing comes, long after a look would have.
        try await Task.sleep(for: .milliseconds(300))

        #expect(ends.said == 0)
    }
}
