//
//  PresenceHandlerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelayTestSupport

/// The looks one after another on a clock the test moves, and what the window is told of them.
@MainActor
struct PresenceHandlerTests {
    private let presence = FakeUserPresence()
    private let timing = FakeRetryTiming()
    private let handler: PresenceHandler
    private let told = Told()

    private final class Told {
        var actions: [PresenceAction] = []

        /// How many seconds ago the last input was, as each look says it that was told.
        var idle: [Double?] {
            actions.compactMap { action -> Double?? in
                guard case .looked(let look) = action else {
                    return nil
                }

                return .some(look.lastInput.map { (look.at - $0) / .seconds(1) })
            }
        }
    }

    init() {
        handler = PresenceHandler(presence: presence, timing: timing)
        handler.onAction = { [told] in told.actions.append($0) }
    }

    /// Lets the time pass once the handler waits for it, look by look, and until it looked again.
    private func elapse(_ seconds: Int) async {
        for _ in 0..<seconds / 5 {
            await waitUntil { presence.waiting == 1 }

            let waits = presence.waits.count

            presence.elapse(.seconds(5))
            await waitUntil { presence.waits.count > waits }
        }
    }

    @Test func windowHearsOfALookWhenItIsTimeToTell() async {
        presence.touch()
        handler.execute(.watch)
        #expect(told.idle == [0])
        await elapse(55)
        #expect(told.idle == [0])
        await elapse(5)
        #expect(told.idle == [0, 60])
        presence.touch()
        await elapse(5)
        #expect(told.idle == [0, 60, 5])
        #expect(presence.waits.allSatisfy { $0 == .seconds(5) })
    }

    /// Asked for, it looks at once, whatever it finds, and there is still one wait.
    @Test func askedForItLooksAtOnce() async {
        presence.touch()
        handler.execute(.watch)
        await waitUntil { presence.waiting == 1 }
        presence.elapse(.seconds(3))
        handler.execute(.look(after: .zero))
        #expect(told.idle == [0, 3])
        await waitUntil { presence.waits.count == 2 && presence.waiting == 1 }
        #expect(presence.waiting == 1)
    }

    /// Asked for one in a while, it takes the last wish alone.
    @Test func lookThatIsAskedForInAWhileComesOnce() async {
        presence.touch()
        handler.execute(.watch)
        handler.execute(.look(after: .milliseconds(700)))
        handler.execute(.look(after: .milliseconds(600)))
        await waitUntil { timing.waiting == 1 }
        timing.elapse(.milliseconds(599))
        try? await Task.sleep(for: .milliseconds(30))
        #expect(told.idle == [0])
        timing.elapse(.milliseconds(1))
        await waitUntil { told.idle.count == 2 }
        timing.elapse(.seconds(5))
        try? await Task.sleep(for: .milliseconds(30))
        #expect(told.idle == [0, 0])
    }

    /// The Mac wakes: it is looked at at once, and nothing is known of the last input until
    /// somebody touches it.
    @Test func wakeIsLookedAtAtOnce() async {
        presence.touch()
        handler.execute(.watch)
        await waitUntil { presence.waiting == 1 }
        presence.sleep(.seconds(20))
        #expect(told.idle == [0, nil])
        await waitUntil { presence.waits.count == 2 && presence.waiting == 1 }
        await elapse(10)
        #expect(told.idle == [0, nil])
        presence.elapse(.seconds(1))
        presence.touch()
        presence.elapse(.seconds(4))
        await waitUntil { told.idle.count == 3 }
        #expect(told.idle == [0, nil, 4])
    }

    /// Closed with a key pressed a moment ago: said before the Mac sleeps, with that key.
    @Test func closedLidIsToldAtOnce() {
        presence.touch()
        handler.execute(.watch)
        presence.elapse(.seconds(3))
        presence.onEvent(.willSleep)

        guard case .fallingAsleep(let look) = told.actions.last else {
            Issue.record("\(told.actions)")

            return
        }

        #expect(look.lastInput == look.at - .seconds(3))
    }

    /// While nobody touches the Mac and its screens are dark nothing is looked at; who comes back
    /// lights them up.
    @Test func darkScreensAreNotLookedAt() async {
        presence.touch()
        handler.execute(.watch)
        await waitUntil { presence.waiting == 1 }
        presence.onEvent(.screensSlept)

        guard case .looked(let look) = told.actions.last else {
            Issue.record("\(told.actions)")

            return
        }

        #expect(look.areScreensDark)

        // Somebody was there a moment ago, as with a corner that turns the screens off.
        await waitUntil { presence.waits.count == 2 && presence.waiting == 1 }
        await elapse(115)
        await waitUntil { presence.waiting == 1 }
        presence.elapse(.seconds(5))
        await waitUntil { presence.waiting == 0 }
        try? await Task.sleep(for: .milliseconds(30))
        #expect(presence.waiting == 0)
        #expect(told.idle.count == 2)

        presence.elapse(.seconds(3_600))
        presence.touch()
        presence.elapse(.seconds(1))
        presence.onEvent(.screensWoke)
        #expect(told.idle.last == 1)
        await waitUntil { presence.waiting == 1 }
        #expect(presence.waiting == 1)
    }

    @Test func nothingIsLookedAtWithNobodyToTell() async {
        presence.onEvent(.woke)
        presence.onEvent(.willSleep)
        handler.execute(.look(after: .zero))
        presence.onEvent(.woke)
        #expect(told.actions.isEmpty)
        presence.elapse(.seconds(1))
        presence.touch()
        handler.execute(.watch)
        #expect(told.idle == [0])
        await waitUntil { presence.waiting == 1 }

        handler.execute(.rest)
        await waitUntil { presence.waiting == 0 }
        #expect(presence.waiting == 0)
        presence.onEvent(.screensWoke)
        #expect(told.idle == [0])

        // The next agent hears it anew.
        presence.elapse(.seconds(2))
        handler.execute(.watch)
        #expect(told.idle == [0, 2])
        #expect(told.actions.allSatisfy { if case .looked(let look) = $0 { look.isForAll } else { false } })
    }

    /// The moment a mark came is said whether anybody is told yet or not: the first one comes
    /// before its agent answers.
    @Test func marksAreTimedAtOnce() {
        presence.elapse(.seconds(7))
        handler.execute(.timeMarks)
        #expect(told.actions == [.marksCame(at: presence.read().awake)])
    }

    /// The system is asked not to slow the looks until ten minutes after the last input.
    @Test func looksAreOnTimeForTenMinutes() async {
        presence.touch()
        handler.execute(.watch)
        #expect(presence.isOnTime)
        await elapse(595)
        #expect(presence.isOnTime)
        await elapse(5)
        #expect(!presence.isOnTime)
        presence.touch()
        await elapse(5)
        #expect(presence.isOnTime)
        handler.execute(.rest)
        #expect(!presence.isOnTime)
    }

    /// Quitting looks a last time, says so after half a second, and looks no more.
    @Test func quittingLooksOnce() async {
        presence.touch()
        handler.execute(.watch)
        presence.elapse(.seconds(2))
        handler.execute(.leave)

        guard case .leaving(let look) = told.actions.last else {
            Issue.record("\(told.actions)")

            return
        }

        #expect(look.lastInput == look.at - .seconds(2))
        #expect(!presence.isOnTime)
        await waitUntil { timing.waiting == 1 }
        timing.elapse(PresenceHandler.goodbyeLimit)
        await waitUntil { told.actions.last == .goodbyeOver }
        #expect(told.actions.last == .goodbyeOver)

        let count = told.actions.count

        handler.execute(.watch)
        presence.onEvent(.screensWoke)
        #expect(told.actions.count == count)
    }
}
