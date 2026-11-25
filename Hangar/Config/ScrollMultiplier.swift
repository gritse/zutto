//
//  ScrollMultiplier.swift
//  Hangar
//

import Foundation

/// How far scrolling goes, in the words of Ghostty's `mouse-scroll-multiplier`: one
/// multiplier for precise devices such as a trackpad, one for the notches of a mouse wheel.
nonisolated struct ScrollMultiplier: Equatable, Sendable {
    /// The smallest and largest multiplier. A value outside is moved to the nearest end.
    static let range = 0.01...10_000.0

    var precision = 1.0

    var discrete = 3.0

    init(precision: Double = 1, discrete: Double = 3) {
        self.precision = precision.clamped(to: Self.range)
        self.discrete = discrete.clamped(to: Self.range)
    }

    /// Reads a setting value, as Ghostty does: a bare number for both kinds of device, or
    /// `precision:` and `discrete:` pairs separated by a comma. A kind that is left out
    /// keeps its default. Anything else is not a value.
    init?(_ text: String) {
        if let number = Double(text.trimmingCharacters(in: .whitespaces)) {
            self.init(precision: number, discrete: number)

            return
        }

        var multiplier = ScrollMultiplier()

        for pair in text.split(separator: ",") {
            let parts = pair.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }

            guard parts.count == 2, let number = Double(parts[1]) else {
                return nil
            }

            switch parts[0].lowercased() {
            case "precision":
                multiplier.precision = number.clamped(to: Self.range)

            case "discrete":
                multiplier.discrete = number.clamped(to: Self.range)

            default:
                return nil
            }
        }

        self = multiplier
    }
}
