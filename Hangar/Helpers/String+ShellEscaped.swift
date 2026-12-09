//
//  String+ShellEscaped.swift
//  Hangar
//

import Foundation

nonisolated extension String {
    /// The characters a shell reads as more than themselves, as Ghostty escapes them.
    private static let shellSpecialCharacters: Set<Character> = [
        "\\", " ", "(", ")", "[", "]", "{", "}", "<", ">", "\"", "'", "`",
        "!", "#", "$", "&", ";", "|", "*", "?", "\t",
    ]

    /// The text as one word of a shell's line, with a backslash in front of each space
    /// and each character the shell reads as more than itself. This is how Ghostty
    /// writes a pasted file's path, and how one is typed by hand: it reads as the path
    /// in a shell and still looks like it in a program that takes the text as it is.
    var shellEscaped: String {
        var escaped = ""

        for character in self {
            if Self.shellSpecialCharacters.contains(character) {
                escaped.append("\\")
            }

            escaped.append(character)
        }

        return escaped
    }
}
