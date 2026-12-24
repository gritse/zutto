//
//  Platform+WallClock.swift
//  Zutto
//

import Foundation

// The moment by the machine's wall clock, the same call on both systems: what a
// session says of when a state of its program began (`RelayProgramStatus.entered`).

nonisolated extension Platform {
    /// Now by the wall clock, in whole milliseconds since 1970, or `nil` when the
    /// system cannot say or its clock is not after 1970: such a moment is said as
    /// not known, and never as a number.
    ///
    /// It is the clock a person reads, so it can be set, forward or back, while a
    /// session runs: a time taken from it says what the clock said then.
    package static func wallClockMilliseconds() -> Int? {
        var time = timespec()

        guard clock_gettime(CLOCK_REALTIME, &time) == 0, time.tv_sec > 0 else {
            return nil
        }

        // A clock that is set to no number of milliseconds says no moment either.
        let (whole, wholeOverflows) = Int(time.tv_sec).multipliedReportingOverflow(by: 1000)
        let (moment, overflows) = whole.addingReportingOverflow(Int(time.tv_nsec) / 1_000_000)

        guard !wholeOverflows, !overflows else {
            return nil
        }

        return moment
    }
}
