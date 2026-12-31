//
//  PushMoment.swift
//  Zutto Agent
//

import ZuttoRelay

/// A moment by the machine's two clocks, in milliseconds.
///
/// `steady` goes on in a sleep and cannot be set: whatever waits, and whoever is there, goes by
/// it. `wall` can be set at any time, and is what a program's record and what is kept between
/// two runs of the agent are written in.
nonisolated struct PushMoment: Equatable, Sendable {
    /// Since 1970.
    var wall: Int

    /// Since some moment that is the same for one run of the agent.
    var steady: Int

    /// What `steady` counts from.
    private static let beginning = ContinuousClock.now

    /// The moment now, or `nil` while the system cannot say it.
    @Sendable static func now() -> PushMoment? {
        Platform.wallClockMilliseconds().map { wall in
            PushMoment(wall: wall, steady: Int(beginning.duration(to: .now) / .milliseconds(1)))
        }
    }
}
