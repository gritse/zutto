//
//  RelayInboxTests.swift
//  ZuttoTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The inbox makes a thread wait, so these tests start threads and wait for real time to
/// pass, a few milliseconds at a time. They assert what happened, not how long it took.
@MainActor
struct RelayInboxTests {
    private static let longEnough = Duration.milliseconds(200)

    @Test func inputsComeOutInTheOrderTheyWerePutIn() async {
        let inbox = RelayInbox()

        inbox.shellPrinted([1])
        inbox.put(.programStatusCleared)
        inbox.shellPrinted([2])
        inbox.put(.shellExited(code: 0))
        inbox.close()

        var taken: [RelayInput] = []

        for await input in inbox.inputs {
            taken.append(input)
        }

        #expect(taken == [
            .shellPrinted([1]),
            .programStatusCleared,
            .shellPrinted([2]),
            .shellExited(code: 0),
        ])
    }

    @Test func shellWaitsWhileTooMuchOfItsOutputIsUnread() async throws {
        let inbox = RelayInbox(limit: 4)
        let printed = Mutex(0)

        Thread.detachNewThread {
            inbox.shellPrinted([1, 2, 3])
            printed.withLock { $0 += 1 }

            inbox.shellPrinted([4, 5])
            printed.withLock { $0 += 1 }
        }

        try await Task.sleep(for: Self.longEnough)

        #expect(printed.withLock { $0 } == 1)

        inbox.giveBack(3)

        await waitUntil { printed.withLock { $0 } == 2 }

        #expect(printed.withLock { $0 } == 2)
    }

    /// The thread that reads the shell is held back after its output is in the inbox,
    /// not before. Otherwise the end of the shell, which another thread reports, could
    /// get in front of output that was already read.
    @Test func outputIsInTheInboxBeforeTheShellWaits() async throws {
        let inbox = RelayInbox(limit: 4)
        let returned = Mutex(false)

        Thread.detachNewThread {
            inbox.shellPrinted([1, 2, 3, 4])
            returned.withLock { $0 = true }
        }

        try await Task.sleep(for: Self.longEnough)

        #expect(!returned.withLock { $0 })

        inbox.put(.shellExited(code: 0))
        inbox.close()

        var taken: [RelayInput] = []

        for await input in inbox.inputs {
            taken.append(input)
        }

        #expect(taken == [.shellPrinted([1, 2, 3, 4]), .shellExited(code: 0)])
    }

    @Test func whatIsNotTheShellsOutputNeverWaits() {
        let inbox = RelayInbox(limit: 2)

        inbox.shellPrinted([1])
        inbox.put(.appPrinted([2, 3, 4]))
        inbox.put(.programStatusCleared)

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

    // MARK: Room for more than the shell's output

    /// The inputs that are in the inbox once it is closed.
    private func inputs(of inbox: RelayInbox) async -> [RelayInput] {
        inbox.close()

        var taken: [RelayInput] = []

        for await input in inbox.inputs {
            taken.append(input)
        }

        return taken
    }

    @Test func roomIsToldAtOnceWhereThereIsSomeAndOnce() async {
        let inbox = RelayInbox()

        inbox.shellPrinted([1, 2])
        inbox.tellWhenShown(downTo: 2)
        inbox.giveBack(2)

        #expect(await inputs(of: inbox) == [.shellPrinted([1, 2]), .windowHasRoom])
    }

    /// What was sent beside the shell's output counts as that does, and the room is told
    /// when enough of both was shown, in its place among the inputs.
    @Test func roomIsToldOnceEnoughWasShown() async {
        let inbox = RelayInbox()

        inbox.shellPrinted([1, 2])
        inbox.alsoSent(3)
        inbox.tellWhenShown(downTo: 1)

        #expect(!inbox.isShown(downTo: 4))
        #expect(inbox.isShown(downTo: 5))

        inbox.giveBack(3)
        inbox.put(.programStatusCleared)
        inbox.giveBack(1)
        inbox.put(.lookAtShell)
        inbox.giveBack(1)

        #expect(await inputs(of: inbox) == [.shellPrinted([1, 2]), .programStatusCleared, .windowHasRoom, .lookAtShell])
    }

    @Test func roomIsNotToldUnlessThatWasAsked() async {
        let inbox = RelayInbox()

        inbox.shellPrinted([1])
        inbox.giveBack(1)

        #expect(await inputs(of: inbox) == [.shellPrinted([1])])
    }
}
