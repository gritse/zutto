//
//  SleepMeter.swift
//  Zutto
//

/// How long this machine was awake and how long it slept since the meter was made: what one
/// of the system's clocks counts and the other does not, so that neither a clock that is set
/// nor a program that stood still passes for a sleep.
public nonisolated struct SleepMeter: Sendable {
    private let start = ContinuousClock.now
    private let awakeStart = SuspendingClock.now

    public init() {}

    /// The time the machine was awake.
    public var awake: Duration {
        awakeStart.duration(to: .now)
    }

    /// The time it slept. The two clocks are read one after the other, so it is a little off
    /// either way: what is less than a second is nothing.
    public var asleep: Duration {
        start.duration(to: .now) - awake
    }
}
