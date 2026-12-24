//
//  TimeAmount+Duration.swift
//  Zutto
//

internal import NIOCore

extension TimeAmount {
    /// A limit as the event loop counts it. One too long to count is the longest
    /// there is.
    init(_ duration: Duration) {
        let (seconds, attoseconds) = duration.components
        let (whole, isTooLong) = seconds.multipliedReportingOverflow(by: 1_000_000_000)

        guard !isTooLong else {
            self = .nanoseconds(seconds < 0 ? 0 : .max)

            return
        }

        self = .nanoseconds(max(whole &+ attoseconds / 1_000_000_000, 0))
    }
}
