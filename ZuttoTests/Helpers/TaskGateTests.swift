//
//  TaskGateTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// A gate lets no more than its number of tasks work at once, takes the others in the
/// order they came, and makes room also when the work throws.
@MainActor
struct TaskGateTests {
    private struct Refused: Error {}

    /// Work that is held until a test lets it go.
    @MainActor
    private final class Held {
        private(set) var started: [Int] = []
        private(set) var finished: [Int] = []
        private var waiting: [Int: CheckedContinuation<Void, Never>] = [:]

        func work(_ number: Int) async {
            started.append(number)

            await withCheckedContinuation { waiting[number] = $0 }

            finished.append(number)
        }

        func letGo(_ number: Int) {
            waiting.removeValue(forKey: number)?.resume()
        }
    }

    @Test func noMoreThanTheLimitWorkAtOnceAndTheOthersFollowInOrder() async {
        let gate = TaskGate(limit: 2)
        let held = Held()

        var tasks: [Task<Void, Never>] = []

        // Each has come to the gate before the next is started: tasks that are
        // started together do not arrive in the order they were made.
        for number in 1...5 {
            tasks.append(Task {
                await gate.run {
                    await held.work(number)
                }
            })

            await waitUntil(timeout: .seconds(60)) { held.started.count + gate.waitingCount == number }
        }

        #expect(gate.waitingCount == 3)

        // Nothing more starts while both places are taken.
        try? await Task.sleep(for: .milliseconds(50))

        #expect(held.started == [1, 2])
        #expect(gate.inside == 2)

        held.letGo(2)

        await waitUntil(timeout: .seconds(60)) { held.started.count == 3 }

        #expect(held.started == [1, 2, 3])
        #expect(gate.inside == 2)

        // One leaves at a time, and the next has come in before another does: two that
        // leave together let two in, and nothing says which of those starts first.
        for (number, started) in [(1, 4), (3, 5), (4, 5), (5, 5)] {
            held.letGo(number)

            await waitUntil(timeout: .seconds(60)) { held.started.count == started }
        }

        for task in tasks {
            await task.value
        }

        #expect(held.started == [1, 2, 3, 4, 5])
        #expect(held.finished.count == 5)
        #expect(gate.inside == 0)
    }

    @Test func workThatThrowsMakesRoomForTheNext() async throws {
        let gate = TaskGate(limit: 1)

        await #expect(throws: Refused.self) {
            try await gate.run { () async throws(Refused) -> Void in
                throw Refused()
            }
        }

        #expect(gate.inside == 0)
        #expect(await gate.run { 7 } == 7)
    }

    @Test func gateWithNoPlaceStillLetsOneIn() async {
        let gate = TaskGate(limit: 0)

        #expect(gate.limit == 1)
        #expect(await gate.run { "in" } == "in")
    }
}
