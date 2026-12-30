//
//  SleepMeter.swift
//  Zutto
//

import Synchronization

/// How long this machine was awake and how long it was away, asleep or paused, since the meter
/// was made.
///
/// A machine that slept is told by two of the system's clocks, one of which counts the time
/// asleep and one does not. A virtual machine that its host paused has neither of them count:
/// only its wall clock goes ahead, once it is set right. So a wall clock that went ahead of
/// the others by `leastJump` at once is taken for time away, too. It is the same when somebody
/// sets the time forward, which costs whoever holds something after a sleep that while. One
/// that is set back says nothing, and neither does one that is corrected little by little.
public nonisolated final class SleepMeter: Sendable {
    /// What the clocks say in one moment, each since a beginning of its own.
    struct Clocks: Equatable, Sendable {
        /// Stands still while the machine sleeps or is paused.
        var awake: Duration

        /// Stands still while it is paused alone.
        var all: Duration

        /// The one a person reads, or `nil` when the system cannot say it.
        var wall: Duration?
    }

    /// How long the machine was awake and away, in all.
    public struct Reading: Equatable, Sendable {
        public var awake = Duration.zero

        /// The clocks are read one after the other, so it is a little off either way: what is
        /// less than a second is nothing.
        public var asleep = Duration.zero
    }

    /// How far the wall clock has to go ahead between two readings to count.
    static let leastJump = Duration.seconds(5)

    private struct State {
        var clocks: Clocks
        var reading = Reading()
    }

    private let state: Mutex<State>
    private let clocks: @Sendable () -> Clocks

    public convenience init() {
        let awake = SuspendingClock.now
        let all = ContinuousClock.now

        self.init {
            Clocks(
                awake: awake.duration(to: .now),
                all: all.duration(to: .now),
                wall: Platform.wallClockMilliseconds().map { .milliseconds($0) }
            )
        }
    }

    init(clocks: @escaping @Sendable () -> Clocks) {
        self.clocks = clocks
        state = Mutex(State(clocks: clocks()))
    }

    /// The times up to now. What the wall clock did is known by its last reading: whoever wants
    /// to hear of a pause asks now and then.
    public func read() -> Reading {
        state.withLock { state in
            let before = state.clocks
            let now = clocks()
            let awake = now.awake - before.awake
            let asleep = (now.all - before.all) - awake
            var away = asleep

            if let wall = now.wall, let wallBefore = before.wall, wall - wallBefore - awake - asleep >= Self.leastJump {
                away = wall - wallBefore - awake
            }

            state.clocks = now
            state.reading.awake += awake
            state.reading.asleep += away

            return state.reading
        }
    }
}
