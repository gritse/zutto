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
    }

    init() {
        handler = PresenceHandler(presence: presence)
        handler.onAction = { [told] action in
            if case .found(let isSomebodyThere) = action {
                told.findings.append(isSomebodyThere)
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

    /// It is looked at once, however often the window asks.
    @Test func secondWatchIsTheFirst() async {
        handler.execute(.watch)
        handler.execute(.watch)
        await waitUntil { presence.waiting == 1 }
        #expect(presence.waits.count == 1)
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
}
