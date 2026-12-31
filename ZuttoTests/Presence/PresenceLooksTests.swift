//
//  PresenceLooksTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoProtocol

/// When the last input at the Mac was, look by look, and when it is time to tell the agents; and
/// that it makes no difference whether the system counts the time asleep in the time since the
/// last input.
struct PresenceLooksTests {
    /// A Mac as the looks see it.
    private struct Mac {
        var countsSleep = false
        var reading = PresenceReading(sinceInput: .zero, awake: .seconds(1_000), asleep: .zero)
        var looks = PresenceLooks()
        var areScreensDark = false

        mutating func pass(_ seconds: Double) {
            reading.awake += .seconds(seconds)
            reading.sinceInput += .seconds(seconds)
        }

        /// The person touches it, so many seconds ago.
        mutating func touch(_ seconds: Double = 0) {
            reading.sinceInput = .seconds(seconds)
        }

        mutating func sleep(_ seconds: Double) {
            reading.asleep += .seconds(seconds)

            if countsSleep {
                reading.sinceInput += .seconds(seconds)
            }
        }

        mutating func look() -> PresenceLook {
            looks.take(reading, areScreensDark: areScreensDark)
        }

        /// How many seconds ago the last input was, as a look finds it.
        mutating func idle() -> Double? {
            let look = look()

            return look.lastInput.map { (look.at - $0) / .seconds(1) }
        }

        /// After how many seconds of looks every five the agents are told, with somebody who
        /// touches the Mac before each look until a second.
        mutating func told(within seconds: Int, typingUntil end: Int = 0) -> [Int] {
            var told = look().isForAll ? [0] : []

            for second in stride(from: 5, through: seconds, by: 5) {
                pass(5)

                if second <= end {
                    touch()
                }

                if look().isForAll {
                    told.append(second)
                }
            }

            return told
        }
    }

    // MARK: The last input

    @Test(arguments: [true, false])
    func looksSayWhenTheLastInputWas(countsSleep: Bool) {
        var mac = Mac(countsSleep: countsSleep)

        #expect(mac.idle() == 0)
        mac.pass(50)
        mac.touch()
        mac.pass(10)
        #expect(mac.idle() == 10)
        mac.pass(3_600)
        #expect(mac.idle() == 3_610)
    }

    /// Whoever started the app touched the Mac at some time, and nobody has to be there.
    @Test func firstLookBelievesTheSystem() {
        var mac = Mac()

        mac.pass(500)
        #expect(mac.idle() == 500)
    }

    /// An input a moment before a look is counted a moment after it: the look after that one finds
    /// it, though it says that it was before the look in between.
    @Test func inputThatIsCountedLateIsFound() {
        var mac = Mac()

        _ = mac.look()
        mac.pass(5)
        #expect(mac.idle() == 5)
        mac.pass(5)
        mac.touch(5.3)
        #expect(mac.idle() == 5.3)
    }

    /// Two readings of the same input differ by a little: it is the same one.
    @Test func sameInputIsNoNewOne() {
        var mac = Mac()
        let first = mac.look().lastInput

        for _ in 0..<50 {
            mac.pass(5)
            mac.reading.sinceInput -= .milliseconds(1)
            #expect(mac.look().lastInput == first)
        }
    }

    // MARK: A sleep

    /// The person typed, closed the lid, and the Mac wakes by itself at night: with the system's
    /// word that it goes to sleep, and without.
    @Test(arguments: [true, false], [true, false])
    func macThatWakesByItselfSaysNothing(countsSleep: Bool, isTold: Bool) {
        var mac = Mac(countsSleep: countsSleep)

        _ = mac.look()
        mac.pass(10)
        mac.touch()
        mac.pass(5)

        if isTold {
            #expect(mac.looks.leave(mac.reading).lastInput == .seconds(1_010))
        }

        mac.sleep(3_600)

        for _ in 0..<4 {
            let look = mac.look()

            #expect(look.lastInput == nil)
            #expect(!look.isForAll)
            mac.pass(5)
        }
    }

    @Test(arguments: [true, false])
    func whoOpensTheLidAndTypesIsFound(countsSleep: Bool) {
        var mac = Mac(countsSleep: countsSleep)

        _ = mac.look()
        mac.pass(30)
        mac.sleep(3_600)
        #expect(mac.look().lastInput == nil)
        mac.pass(0.1)
        #expect(mac.look().lastInput == nil)
        mac.pass(3)
        mac.touch()

        let touched = mac.reading.awake

        mac.pass(2)

        let look = mac.look()

        #expect(look.lastInput == touched)
        #expect(look.isForAll)
    }

    /// Somebody chooses Sleep and touches the Mac once more before it sleeps: they are gone all the
    /// same. When it does not sleep after all, or woke at once, only what is touched from there on
    /// counts.
    @Test(arguments: [true, false])
    func whoSendsTheMacToSleepIsGoneUntilTheyTouchItAgain(wakes: Bool) {
        var mac = Mac()

        _ = mac.look()
        mac.pass(5)
        mac.touch()
        mac.pass(1)
        #expect(mac.looks.leave(mac.reading).lastInput == .seconds(1_005))
        #expect(mac.look().lastInput == nil)
        mac.pass(1)
        mac.touch()
        mac.pass(4)
        #expect(mac.look().lastInput == nil)

        if wakes {
            mac.looks.wake()
        } else {
            mac.pass(20)
            mac.touch()
            mac.pass(4.9)
            #expect(mac.look().lastInput == nil)
            mac.pass(0.1)
        }

        #expect(mac.look().lastInput == nil)
        mac.pass(1)
        mac.touch()
        mac.pass(4)
        #expect(mac.idle() == 4)
    }

    /// What is shorter than a sleep, as two clocks that are read one after the other, is none.
    @Test func momentIsNoSleep() {
        var mac = Mac()

        _ = mac.look()
        mac.pass(60)
        mac.sleep(0.5)
        #expect(mac.idle() == 60)
    }

    // MARK: When to tell

    /// Three times a minute at most while somebody types; then each minute for an hour.
    @Test func agentsAreToldWhileSomebodyTypesAndForAnHourAfter() {
        var mac = Mac()
        let told = mac.told(within: 4_000, typingUntil: 60)

        #expect(told.prefix(4) == [0, 20, 40, 60])
        #expect(told.dropFirst(4) == ArraySlice(stride(from: 120, to: 3_660, by: 60)))
    }

    /// A single key after a while is told at the next look, as what the agents know is old.
    @Test func firstKeyAfterAWhileIsToldAtOnce() {
        var mac = Mac()

        #expect(mac.told(within: 30) == [0])
        mac.pass(5)
        mac.touch()
        #expect(mac.look().isForAll)
        mac.pass(5)
        mac.touch()
        #expect(!mac.look().isForAll)
        // Twenty seconds after the key that is known.
        mac.pass(5)
        mac.pass(5)
        #expect(!mac.look().isForAll)
        mac.pass(5)
        #expect(mac.look().isForAll)
    }

    /// With the screens dark nothing is said again, and nothing looked at for long.
    @Test func darkScreensAreToldOfOnce() {
        var mac = Mac(areScreensDark: true)

        #expect(mac.told(within: 300) == [0])
        #expect(!PresenceLooks.goOn(after: mac.look()))
        mac.touch()
        #expect(mac.look().isForAll)
        #expect(PresenceLooks.goOn(after: mac.look()))
        mac.looks.tellAgain()
        #expect(mac.look().isForAll)
    }

    /// The times fit together: a word that comes a look late still comes before an agent takes the
    /// app for silent, and it is said for as long as any rule can ask.
    @Test func timesFitTheRules() {
        let silent = CatalogPushRules.usual.apps?[CatalogClient.mac]?.silent ?? 0
        let step = PresenceLooks.step + SystemUserPresence.tolerance

        #expect((PresenceLooks.again + step) * 2 < .seconds(silent))
        #expect(PresenceLooks.longest == .seconds(CatalogPushRules.withinLimits.upperBound))
    }
}
