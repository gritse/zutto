//
//  ConfigLine.swift
//  Hangar
//

import Foundation

/// One line that sets something in a config file of Ghostty's `key = value` format,
/// which Hangar's own config, its themes and Ghostty's config are all written in.
nonisolated struct ConfigLine: Equatable, Sendable {
    let key: String

    /// The value, without the double quotes it may be written in, as in
    /// `theme = "Xcode Dark hc"`: Ghostty takes the quotes off, and so does this.
    let value: String

    /// Reads a line. `nil` for a line that sets nothing: a blank line, a `#` comment,
    /// and a line without `=`.
    init?(_ line: some StringProtocol) {
        let line = line.trimmingCharacters(in: .whitespaces)

        guard !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else {
            return nil
        }

        key = line[..<separator].trimmingCharacters(in: .whitespaces)
        value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces).withoutSurroundingQuotes
    }
}
