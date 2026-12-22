//
//  ConfigNumber.swift
//  Zutto
//

import Foundation

/// How a number is written in the config, and in the settings window's fields.
nonisolated enum ConfigNumber {
    /// Either sign before the decimals is one, whatever the Mac's language is: a person
    /// types the one of their language, or the config's own. None is for thousands.
    private static let decimalSigns: Set<Character> = [".", ",", "٫"]

    /// The number as the config has it: with a point, and no decimals that say
    /// nothing.
    static func text(_ number: Double) -> String {
        shown(number, in: Locale(identifier: "en_US_POSIX"))
    }

    /// The number as the person reads it, with every decimal somebody would type.
    static func shown(_ number: Double, in locale: Locale = .current) -> String {
        number.formatted(.number.precision(.fractionLength(0...6)).grouping(.never).locale(locale))
    }

    /// The number the person typed, or `nil` for a text with anything else in it.
    static func read(_ typed: String) -> Double? {
        var text = ""

        for character in typed.trimmingCharacters(in: .whitespaces) {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                text += String(digit)
            } else if decimalSigns.contains(character) {
                text += "."
            } else {
                return nil
            }
        }

        return Double(text)
    }
}
