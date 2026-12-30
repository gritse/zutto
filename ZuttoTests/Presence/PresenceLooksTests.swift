//
//  PresenceLooksTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// When somebody counts as being at the Mac, look by look, and that it makes no difference
/// whether the system counts the time asleep in the time since the last input.
struct PresenceLooksTests {
    /// A Mac as the looks see it.
    private struct Mac {
        var countsSleep: Bool
        var reading = PresenceReading(sinceInput: .zero, awake: .seconds(1_000), asleep: .zero)
        var looks = PresenceLooks()

        mutating func pass(_ seconds: Double) {
            reading.awake += .seconds(seconds)
            reading.sinceInput += .seconds(seconds)
        }

        mutating func touch() {
            reading.sinceInput = .zero
        }

        mutating func sleep(_ seconds: Double) {
            reading.asleep += .seconds(seconds)

            if countsSleep {
                reading.sinceInput += .seconds(seconds)
            }
        }

        mutating func find() -> PresenceLooks.Finding {
            looks.take(reading)
        }

        mutating func look() -> Outcome {
            let finding = find()

            return Outcome(isSomebodyThere: finding.isSomebodyThere, next: finding.next)
        }
    }

    /// What a look comes to, but for how long ago the last input was, which has a test of its
    /// own.
    private struct Outcome: Equatable {
        let isSomebodyThere: Bool?
        let next: Duration
    }

    private static func there(_ next: Double) -> Outcome {
        Outcome(isSomebodyThere: true, next: .seconds(next))
    }

    private static let away = Outcome(isSomebodyThere: false, next: .seconds(5))

    private static func notKnown(_ next: Double) -> Outcome {
        Outcome(isSomebodyThere: nil, next: .seconds(next))
    }

    /// How long ago the last input was is said with each look, by the time the Mac was awake,
    /// and never of one before a sleep.
    @Test(arguments: [true, false])
    func looksSayHowLongAgoTheLastInputWas(countsSleep: Bool) {
        var mac = Mac(countsSleep: countsSleep)

        #expect(mac.find().sinceInput == .zero)
        mac.pass(50)
        mac.touch()
        mac.pass(10)
        #expect(mac.find().sinceInput == .seconds(10))
        mac.pass(60)
        #expect(mac.find().sinceInput == .seconds(70))
        mac.looks.leave(mac.reading)
        #expect(mac.find() == PresenceLooks.Finding(isSomebodyThere: false, sinceInput: .seconds(70), next: .seconds(5)))
        mac.sleep(3_600)
        #expect(mac.find().sinceInput == nil)
        mac.pass(5)
        #expect(mac.find().sinceInput == nil)
        mac.pass(4)
        mac.touch()
        mac.pass(1)
        #expect(mac.find().sinceInput == .seconds(1))
    }

    /// A key pressed since the look before is the last input, also as the lid is closed.
    @Test func closedLidKnowsTheLastKey() {
        var mac = Mac(countsSleep: false)

        _ = mac.look()
        mac.pass(30)
        mac.touch()
        mac.pass(3)
        mac.looks.leave(mac.reading)
        #expect(mac.find().sinceInput == .seconds(3))
    }

    @Test func somebodyIsThereForTwoMinutesAfterTheLastInput() {
        var mac = Mac(countsSleep: false)

        #expect(mac.look() == Self.there(60))
        mac.pass(60)
        #expect(mac.look() == Self.there(60))
        mac.pass(60)
        #expect(mac.look() == Self.away)
        mac.pass(5)
        #expect(mac.look() == Self.away)
        mac.pass(3)
        mac.touch()
        mac.pass(2)
        #expect(mac.look() == Self.there(60))
    }

    /// Looked at again just when the two minutes are over, not up to a minute later.
    @Test func nextLookIsWhenItEnds() {
        var mac = Mac(countsSleep: false)

        _ = mac.look()
        mac.pass(10)
        mac.touch()
        mac.pass(50)
        #expect(mac.look() == Self.there(60))
        mac.pass(60)
        #expect(mac.look() == Self.there(10))
        mac.pass(10)
        #expect(mac.look() == Self.away)
    }

    @Test func nobodyMayBeThereAtTheFirstLook() {
        var mac = Mac(countsSleep: false)

        mac.pass(500)
        #expect(mac.look() == Self.away)
    }

    /// The person typed, closed the lid, and the Mac wakes by itself at night.
    @Test(arguments: [true, false])
    func macThatWakesByItselfHasNobody(countsSleep: Bool) {
        var mac = Mac(countsSleep: countsSleep)

        _ = mac.look()
        mac.pass(10)
        mac.touch()
        mac.pass(5)
        mac.sleep(3_600)
        #expect(mac.look() == Self.notKnown(5))
        mac.pass(5)
        #expect(mac.look() == Self.away)
        mac.pass(5)
        #expect(mac.look() == Self.away)
    }

    @Test(arguments: [true, false])
    func whoOpensTheLidAndTypesIsThere(countsSleep: Bool) {
        var mac = Mac(countsSleep: countsSleep)

        _ = mac.look()
        mac.pass(30)
        mac.sleep(3_600)
        #expect(mac.look() == Self.notKnown(5))

        // The system's word that it woke, and the wait that is over, come one after the other.
        mac.pass(0.1)
        #expect(mac.look().isSomebodyThere == nil)
        mac.pass(3)
        mac.touch()
        mac.pass(1.9)
        #expect(mac.look() == Self.there(60))
    }

    /// The lid is closed a moment after a key was pressed.
    @Test func whoClosesTheLidIsGoneUntilTheyTouchTheMac() {
        var mac = Mac(countsSleep: false)

        _ = mac.look()
        mac.pass(5)
        mac.touch()
        mac.pass(1)
        mac.looks.leave(mac.reading)
        #expect(mac.look() == Self.away)

        // The Mac did not sleep after all.
        mac.pass(5)
        #expect(mac.look() == Self.away)
        mac.pass(1)
        mac.touch()
        mac.pass(4)
        #expect(mac.look() == Self.there(60))
    }

    /// What is shorter than a sleep, as two clocks that are read one after the other, is none.
    @Test func momentIsNoSleep() {
        var mac = Mac(countsSleep: false)

        _ = mac.look()
        mac.pass(60)
        mac.sleep(0.5)
        #expect(mac.look() == Self.there(60))
    }
}
