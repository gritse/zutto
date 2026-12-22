//
//  ConfigNumber.swift
//  Zutto
//

import Foundation

/// How a number is written in the config: with a point whatever the Mac's language is,
/// no more than four decimals, and none that say nothing.
nonisolated enum ConfigNumber {
    static func text(_ number: Double) -> String {
        number.formatted(.number.precision(.fractionLength(0...4)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
