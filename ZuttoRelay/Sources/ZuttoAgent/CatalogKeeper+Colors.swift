//
//  CatalogKeeper+Colors.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// The colors in effect, as a Zutto told them last (`CatalogSettings.colors`): handed to
// the holders (`SessionHolding.restyle`), whose watches tell them to every session, and
// to each watched later, so that a session no window shows answers with them. Each tell
// goes to the holders, also the same colors again: a holder takes only other ones, and
// one that kept stale colors under a window that went is set right by the next Zutto
// that connects.
//
// They are kept in a file of their own beside the catalog (`CatalogPlace.colors`), not
// in `settings.json`, so that a holder the agent starts before any Zutto connects, at
// login, has the last ones. A file that is missing or cannot be read is no colors:
// the holders' sessions keep what they have.

extension CatalogKeeper {
    /// The colors in their file, or `nil`.
    static func readColors(at path: String, log: SessionLog) -> WindowColors? {
        guard let data = FileManager.default.contents(atPath: path) else {
            return nil
        }

        guard let colors = try? JSONDecoder().decode(WindowColors.self, from: data), colors.fitTheWire else {
            log.error("The colors in \(path) cannot be read: the sessions keep theirs")

            return nil
        }

        return colors
    }

    /// Takes the colors a Zutto told: hands them to the holders, and writes them when
    /// they are other ones. Colors that a session would not take are dropped.
    func take(colors: WindowColors?) {
        guard let colors else {
            return
        }

        guard colors.fitTheWire else {
            log.error("The colors told were dropped: a session would not take them")

            return
        }

        holding.restyle(with: colors)

        guard colors != settings.colors else {
            return
        }

        settings.colors = colors

        let path = file.place.colors
        let encoder = JSONEncoder()

        encoder.outputFormatting = .sortedKeys

        do {
            try encoder.encode(colors).write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            log.error("The colors were not kept: \(path) could not be written (\(error))")
        }
    }
}
