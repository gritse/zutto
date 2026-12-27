//
//  WaitingTime.swift
//  Zutto
//

import Foundation

/// How long something waits, as short as a row has room for: "now", "4m", "3h", "2d".
enum WaitingTime {
    /// - Parameter since: By the machine's clock, which may be ahead of the phone's: a moment
    ///   that is still to come is now.
    static func text(since: Date, now: Date, locale: Locale = .current) -> String {
        let seconds = Int(now.timeIntervalSince(since))

        guard seconds >= 60 else {
            return String(localized: "now", locale: locale)
        }

        // Rounded down, as a clock counts.
        let style = Duration.UnitsFormatStyle(
            allowedUnits: [.days, .hours, .minutes],
            width: .narrow,
            maximumUnitCount: 1,
            fractionalPart: .hide(rounded: .down)
        )

        return Duration.seconds(seconds).formatted(style.locale(locale))
    }
}
