//
//  PresenceHandlerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The looks one after another on a clock the test moves, and what the window is told of them.
@MainActor
struct PresenceHandlerTests {
    private let presence = FakeUserPresence()
    private let handler: PresenceHandler
    private let told = Told()

    private final class Told {
        var findings: [Bool?] = []
        var sinceInput: Duration?
    }

    init() {
        handler = PresenceHandler(presence: presence)
        handler.onAction = { [told] action in
            if case .found(let isSomebodyThere, let sinceInput) = action {
                told.findings.append(isSomebodyThere)
                told.sinceInput = sinceInput
            }
        }
    }

    /// Lets the time pass once the handler waits for it, and until it looked again.
    private func elapse(_ seconds: Int) async {
        await waitUntil { presence.waiting == 1 }

        let waits = presence.waits.count

        presence.elapse(.seconds(seconds))
        await waitUntil { presence.waits.count > waits }
    }

    @Test func thatSomebodyIsThereIsToldEachTimeAndThatNobodyIsOnce() async {
        presence.touch()
        handler.execute(.watch)
        #expect(told.findings == [true])
        await elapse(60)
        #expect(told.findings == [true, true])
        await elapse(60)
        #expect(told.findings == [true, true, false])
        await elapse(5)
        await elapse(5)
        #expect(told.findings == [true, true, false])
        presence.elapse(.seconds(1))
        presence.touch()
        await elapse(4)
        #expect(told.findings == [true, true, false, true])
    }

    /// One more agent answers: it is looked at at once, for how long ago the last input is now,
    /// and there is still one wait.
    @Test func secondWatchLooksAtOnce() async {
        presence.touch()
        handler.execute(.watch)
        await waitUntil { presence.waiting == 1 }
        presence.elapse(.seconds(20))
        handler.execute(.watch)
        #expect(told.findings == [true, true])
        #expect(told.sinceInput == .seconds(20))
        await waitUntil { presence.waits.count == 2 && presence.waiting == 1 }
        #expect(presence.waiting == 1)
    }

    @Test func wakeIsLookedAtAtOnce() async {
        presence.touch()
        handler.execute(.watch)
        await waitUntil { presence.waiting == 1 }
        presence.sleep(.seconds(20))
        #expect(told.findings == [true, nil])

        // The wait from before the sleep is given up, and the short one is there.
        await waitUntil { presence.waits.count == 2 && presence.waiting == 1 }
        await elapse(5)
        #expect(told.findings == [true, nil, false])
    }

    /// Closed with a key pressed a moment ago: told at once, before the Mac sleeps.
    @Test func closedLidIsToldAtOnce() {
        presence.touch()
        handler.execute(.watch)
        presence.onEvent(.willSleep)
        #expect(told.findings == [true, false])
    }

    /// While nobody is there and the screens are dark nothing is looked at; who comes back
    /// lights them up.
    @Test func darkScreensAreNotLookedAt() async {
        handler.execute(.watch)
        await waitUntil { presence.waiting == 1 }
        presence.onEvent(.screensSlept)
        await waitUntil { presence.waiting == 0 }
        #expect(presence.waiting == 0)
        #expect(told.findings == [false])

        presence.elapse(.seconds(3_600))
        presence.touch()
        presence.elapse(.seconds(1))
        presence.onEvent(.screensWoke)
        #expect(told.findings == [false, true])
        await waitUntil { presence.waiting == 1 }
        #expect(presence.waiting == 1)
    }

    /// Dark screens of somebody who is there still, as with a corner that turns them off: it
    /// is looked at until they are not.
    @Test func darkScreensOfSomebodyWhoIsThereAreLookedAtUntilTheyLeft() async {
        presence.touch()
        handler.execute(.watch)
        presence.onEvent(.screensSlept)
        await waitUntil { presence.waits.count == 2 && presence.waiting == 1 }
        presence.elapse(.seconds(60))
        await waitUntil { presence.waits.count == 3 && presence.waiting == 1 }
        presence.elapse(.seconds(60))
        await waitUntil { told.findings.last == false }
        #expect(told.findings.last == false)
        await waitUntil { presence.waiting == 0 }
        #expect(presence.waits.count == 3)
    }

    @Test func nothingIsLookedAtWithNobodyToTell() async {
        presence.onEvent(.woke)
        #expect(told.findings.isEmpty)
        presence.touch()
        handler.execute(.watch)
        #expect(told.findings == [true])
        await waitUntil { presence.waiting == 1 }

        handler.execute(.rest)
        await waitUntil { presence.waiting == 0 }
        #expect(presence.waiting == 0)
        presence.onEvent(.screensWoke)
        #expect(told.findings == [true])

        // The next agent hears it anew.
        presence.elapse(.seconds(1))
        handler.execute(.watch)
        #expect(told.findings == [true, true])
    }

    /// The system is asked not to slow the looks for as long as somebody is there, and no
    /// longer.
    @Test func looksAreOnTimeWhileSomebodyIsThere() async {
        presence.touch()
        handler.execute(.watch)
        #expect(presence.isOnTime)
        await elapse(60)
        #expect(presence.isOnTime)
        await elapse(60)
        #expect(!presence.isOnTime)
        presence.elapse(.seconds(1))
        presence.touch()
        await elapse(4)
        #expect(presence.isOnTime)
        handler.execute(.rest)
        #expect(!presence.isOnTime)
    }
}
