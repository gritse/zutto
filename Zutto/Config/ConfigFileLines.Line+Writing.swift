//
//  ConfigFileLines.Line+Writing.swift
//  Zutto
//

import Foundation

// New lines, and a line with another value. `insert` says how a new one ends.
nonisolated extension ConfigFileLines.Line {
    static let blank = Self(content: [], end: [])

    /// Whether a line can give the value, whatever space is before it there. Next to none
    /// cannot: a mark that joins the sign before it would hide the `=` or the quotes.
    static func canGive(_ value: String) -> Bool {
        ["key=", "key = "].allSatisfy { Self(content: Array($0.utf8), end: []).giving(value) != nil }
    }

    /// A new line that gives the key the value, or `nil` when no line can.
    init?(setting key: String, to value: String) {
        // No space at the end of the line for an empty value.
        let start = value.isEmpty ? "\(key) =" : "\(key) = "

        guard let line = Self(content: Array(start.utf8), end: []).giving(value) else {
            return nil
        }

        self = line
    }

    /// The line with another value in the place of the one it has: the space around the
    /// value stays, and so do the quotes it is written in. A value that would read as
    /// another one is written in quotes, or without them, as reads right; `nil` when
    /// neither does.
    func giving(_ value: String) -> Self? {
        guard let key = setting?.key, let separator = content.firstIndex(of: UInt8(ascii: "=")) else {
            return nil
        }

        let written = String(decoding: content[(separator + 1)...], as: UTF8.self)
        let old = written.trimmingCharacters(in: .whitespaces)
        let before = written.unicodeScalars.prefix(while: CharacterSet.whitespaces.contains)
        let after = old.isEmpty ? [] : written.unicodeScalars.reversed().prefix(while: CharacterSet.whitespaces.contains).reversed()

        let isQuoted = old != old.withoutSurroundingQuotes
        let forms = isQuoted ? ["\"\(value)\"", value] : [value, "\"\(value)\""]

        for form in forms {
            var text = String.UnicodeScalarView(before)

            text.append(contentsOf: form.unicodeScalars)
            text.append(contentsOf: after)

            let line = Self(content: content[...separator] + Array(String(text).utf8), end: end)

            if line.setting?.key == key, line.setting?.value == value {
                return line
            }
        }

        return nil
    }
}
