//
//  String+ShellQuoted.swift
//  Zutto
//

import Foundation

nonisolated extension String {
    /// The text as one word of a line a POSIX shell reads, whatever is in it: inside
    /// single quotes, where the shell reads nothing but a single quote, which is
    /// written as `'\''`.
    ///
    /// It goes by Unicode scalars, as a shell does: a single quote with a combining
    /// mark after it is one character to Swift, which a search for the character
    /// `'` passes over, and still ends the quotes for the shell.
    public var shellQuoted: String {
        var quoted = String.UnicodeScalarView()

        for scalar in unicodeScalars {
            if scalar == "'" {
                quoted.append(contentsOf: "'\\''".unicodeScalars)
            } else {
                quoted.append(scalar)
            }
        }

        return "'" + String(quoted) + "'"
    }
}
