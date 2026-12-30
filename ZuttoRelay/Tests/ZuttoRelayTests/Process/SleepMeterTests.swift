//
//  SleepMeterTests.swift
//  ZuttoTests
//

import Synchronization
import Testing
@testable import ZuttoRelay

/// What counts for time asleep, by three clocks the test moves.
struct SleepMeterTests {
    private final class ClocksByHand: Sendable {
        private let clocks = Mutex(SleepMeter.Clocks(awake: .zero, all: .zero, wall: .seconds(1_798_570_000)))

        var read: @Sendable () -> SleepMeter.Clocks {
            { self.clocks.withLock { $0 } }
        }

        /// Time goes by, awake, asleep, and paused by the host of a virtual machine.
        func pass(awake: Double = 0, asleep: Double = 0, paused: Double = 0) {
            clocks.withLock { clocks in
                clocks.awake += .seconds(awake)
                clocks.all += .seconds(awake + asleep)
                clocks.wall? += .seconds(awake + asleep + paused)
            }
        }

        func set(wall: Duration?) {
            clocks.withLock { $0.wall = wall }
        }
    }

    private let clocks = ClocksByHand()
    private let meter: SleepMeter

    init() {
        meter = SleepMeter(clocks: clocks.read)
    }

    private func expect(awake: Double, asleep: Double, _ location: SourceLocation = #_sourceLocation) {
        let reading = meter.read()

        #expect(abs(reading.awake / .seconds(1) - awake) < 0.001, sourceLocation: location)
        #expect(abs(reading.asleep / .seconds(1) - asleep) < 0.001, sourceLocation: location)
    }

    @Test func sleepIsWhatOneClockCountsAndTheOtherDoesNot() {
        clocks.pass(awake: 60)
        expect(awake: 60, asleep: 0)
        clocks.pass(awake: 10, asleep: 3_600)
        expect(awake: 70, asleep: 3_600)

        // Also where the wall clock cannot be read.
        clocks.set(wall: nil)
        clocks.pass(asleep: 100)
        expect(awake: 70, asleep: 3_700)
    }

    /// A virtual machine its host paused: only the wall clock knows.
    @Test func pauseIsASleep() {
        clocks.pass(awake: 10, paused: 600)
        expect(awake: 10, asleep: 600)
        clocks.pass(awake: 10, asleep: 50, paused: 100)
        expect(awake: 20, asleep: 750)
    }

    /// A clock that is corrected little by little is no pause, however long that goes on; nor
    /// is one that is set back, which hides none that comes after it.
    @Test func correctedClockIsNoPause() {
        for _ in 0..<100 {
            clocks.pass(awake: 60, paused: 1)
            _ = meter.read()
        }

        expect(awake: 6_000, asleep: 0)
        clocks.pass(awake: 10, paused: -3_600)
        expect(awake: 6_010, asleep: 0)
        clocks.pass(awake: 10, paused: 600)
        expect(awake: 6_020, asleep: 600)
    }

    /// The system's own clocks on a machine that does not sleep.
    @Test func machineThatIsAwakeDoesNotSleep() async throws {
        let meter = SleepMeter()

        try await Task.sleep(for: .milliseconds(200))

        let reading = meter.read()

        #expect(reading.awake >= .milliseconds(150))
        #expect(abs(reading.asleep / .seconds(1)) < 1)
    }
}
