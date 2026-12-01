//
//  String+Quotes.swift
//  Hangar
//

nonisolated extension String {
    /// The text without the pair of double quotes around it, or the text itself when it
    /// is not inside such a pair.
    var withoutSurroundingQuotes: String {
        guard count >= 2, hasPrefix("\""), hasSuffix("\"") else {
            return self
        }

        return String(dropFirst().dropLast())
    }
}
