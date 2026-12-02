//
//  RelayInboxTests.swift
//  HangarTests
//

import Foundation
import Synchronization
import Testing
@testable import Hangar

/// The inbox makes a thread wait, so these tests start threads and wait for real time to
/// pass, a few milliseconds at a time. They assert what happened, not how long it took.
@MainActor
struct RelayInboxTests {
    private static let longEnough = Duration.milliseconds(200)

    @Test func inputsComeOutInTheOrderTheyWerePutIn() async {
        let inbox = RelayInbox()

        inbox.shellPrinted([1])
        inbox.put(.windowResized(cols: 90, rows: 30))
        inbox.shellPrinted([2])
        inbox.put(.shellExited(code: 0))
        inbox.close()

        var taken: [RelayInput] = []

        for await input in inbox.inputs {
            taken.append(input)
        }

        #expect(taken == [
            .shellPrinted([1]),
            .windowResized(cols: 90, rows: 30),
            .shellPrinted([2]),
            .shellExited(code: 0),
        ])
    }

    @Test func shellWaitsWhileTooMuchOfItsOutputIsUnread() async throws {
        let inbox = RelayInbox(limit: 4)
        let printed = Mutex(0)

        Thread.detachNewThread {
            inbox.shellPrinted([1, 2, 3, 4])
            printed.withLock { $0 += 1 }

            inbox.shellPrinted([5])
            printed.withLock { $0 += 1 }
        }

        try await Task.sleep(for: Self.longEnough)

        #expect(printed.withLock { $0 } == 1)

        inbox.taken(.shellPrinted([1, 2, 3, 4]))

        await waitUntil { printed.withLock { $0 } == 2 }

        #expect(printed.withLock { $0 } == 2)
    }

    @Test func whatIsNotTheShellsOutputNeverWaits() {
        let inbox = RelayInbox(limit: 1)

        inbox.shellPrinted([1])
        inbox.put(.appPrinted([2, 3, 4]))
        inbox.put(.windowResized(cols: 90, rows: 30))

        // Had either waited, the test would not get here.
        inbox.close()
    }

    @Test func closingLetsAWaitingShellGo() async {
        let inbox = RelayInbox(limit: 1)
        let printed = Mutex(0)

        Thread.detachNewThread {
            inbox.shellPrinted([1])
            inbox.shellPrinted([2])
            printed.withLock { $0 += 1 }
        }

        inbox.close()

        await waitUntil { printed.withLock { $0 } == 1 }

        #expect(printed.withLock { $0 } == 1)
    }
}
