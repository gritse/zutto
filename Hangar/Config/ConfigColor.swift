//
//  ConfigColor.swift
//  Hangar
//

import Foundation

/// How the config writes a colour: hexadecimal digits, with or without a `#` before
/// them. The one test of a colour value, for reading the config and for a Ghostty import
/// alike, so that both take the same values: those SwiftTerm's `Color.parse` reads.
nonisolated enum ConfigColor {
    /// How many digits a colour has: 4, 8, 12 or 16 bits for each of red, green and blue.
    static let digitCounts = [3, 6, 9, 12]

    /// The digits of a colour, without its `#`, or `nil` for a value that is no colour.
    static func hexDigits(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespaces)
        let digits = text.hasPrefix("#") ? String(text.dropFirst()) : text

        guard digitCounts.contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
            return nil
        }

        return digits
    }
}
