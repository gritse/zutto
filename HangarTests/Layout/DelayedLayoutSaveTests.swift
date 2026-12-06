//
//  DelayedLayoutSaveTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// These tests wait for real time to pass, with delays far shorter than the app's and
/// waits far longer than the delays. They assert what ran, not how long it took.
@MainActor
struct DelayedLayoutSaveTests {
    private static let longEnough = Duration.milliseconds(600)

    private let saves = DelayedLayoutSave(delay: .milliseconds(20), longestWait: .milliseconds(200))

    @Test func appWaitsOneSecondAndAtMostFive() {
        #expect(DelayedLayoutSave.delay == .seconds(1))
        #expect(DelayedLayoutSave.longestWait == .seconds(5))
    }

    @Test func severalRequestsEndInOneSaveTheLastOne() async throws {
        var ran: [Int] = []

        for request in 1...4 {
            saves.schedule { ran.append(request) }
        }

        #expect(ran.isEmpty)

        try await Task.sleep(for: Self.longEnough)

        #expect(ran == [4])
    }

    @Test func cancelledSaveDoesNotRun() async throws {
        var runs = 0

        saves.schedule { runs += 1 }
        saves.cancel()

        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 0)
    }

    @Test func saveCanBeScheduledAgainAfterItRan() async throws {
        var runs = 0

        saves.schedule { runs += 1 }
        try await Task.sleep(for: Self.longEnough)

        saves.schedule { runs += 1 }
        try await Task.sleep(for: Self.longEnough)

        #expect(runs == 2)
    }
}
