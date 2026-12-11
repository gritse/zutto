//
//  RelayPainter+CharacterSets.swift
//  Zutto
//

import SwiftTerm

// The character sets as a paint sets them.

nonisolated extension RelayPainter {
    /// The sets designated to G0 to G3, and the shift that invokes one of them.
    static func characterSets(_ designations: [UInt8?], invoked: Int) -> String {
        let intermediates = ["(", ")", "*", "+"]
        var text = ""

        for (intermediate, designation) in zip(intermediates, designations) {
            if let designation {
                text += "\u{1B}" + intermediate + String(UnicodeScalar(designation))
            }
        }

        switch invoked {
        case 1: text += "\u{0E}"
        case 2: text += "\u{1B}n"
        case 3: text += "\u{1B}o"
        default: break
        }

        return text
    }
}
