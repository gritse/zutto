//
//  String+ShellQuoted.swift
//  Zutto
//

import Foundation

nonisolated extension String {
    /// The text as one word of a line a POSIX shell reads, whatever is in it: inside
    /// single quotes, where the shell reads nothing but a single quote, which is
    /// written as `'\''`.
    public var shellQuoted: String {
        "'" + replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
