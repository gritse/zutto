//
//  String+ShellEscaped.swift
//  Zutto
//

import Foundation

nonisolated extension String {
    /// The characters a shell reads as more than themselves, as Ghostty escapes them:
    /// as Unicode scalars, which is what a shell goes by. With a combining mark after
    /// it, one of them is another character to Swift and the same one to a shell.
    private static let shellSpecialCharacters: Set<Unicode.Scalar> = [
        "\\", " ", "(", ")", "[", "]", "{", "}", "<", ">", "\"", "'", "`",
        "!", "#", "$", "&", ";", "|", "*", "?", "\t",
    ]

    /// The text as one word of a shell's line, with a backslash in front of each space
    /// and each character the shell reads as more than itself. This is how Ghostty
    /// writes a pasted file's path, and how one is typed by hand: it reads as the path
    /// in a shell and still looks like it in a program that takes the text as it is.
    var shellEscaped: String {
        var escaped = String.UnicodeScalarView()

        for scalar in unicodeScalars {
            if Self.shellSpecialCharacters.contains(scalar) {
                escaped.append("\\")
            }

            escaped.append(scalar)
        }

        return String(escaped)
    }
}
