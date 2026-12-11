//
//  CatalogKeeper+Settings.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// The settings of the Zutto on this Mac (`CatalogSettings`), which it tells the agent
// at every connection and whenever they change, for what the agent does with nobody
// asking: they are kept in a file of their own beside the catalog
// (`CatalogPlace.settings`), not in it, so that they are no change of the catalog and
// an agent that does not know them leaves them as they are. A file that is missing
// or cannot be read is the settings as they are when never told (on), and one that
// cannot be read is written anew at the next tell.
//
// The colors in effect (`CatalogSettings.colors`) are of the moment, and are not
// written: they go to the holders (`SessionHolding.restyle`), which hand them to every
// session that no window shows.

extension CatalogKeeper {
    /// The settings in their file, or those never told.
    static func readSettings(at path: String, log: SessionLog) -> CatalogSettings {
        guard let data = FileManager.default.contents(atPath: path) else {
            return CatalogSettings()
        }

        guard let settings = try? JSONDecoder().decode(CatalogSettings.self, from: data) else {
            log.error("The settings in \(path) cannot be read: they are taken as never told")

            return CatalogSettings()
        }

        return settings
    }

    /// Takes what a `settings` request tells, and writes it when it changes
    /// anything: done, or 74 when the file did not take it, which then changes
    /// nothing. What it tells is put into the file's object as it is, so that a
    /// setting this agent does not know, which a newer one wrote, stays.
    func take(settingsOf request: CatalogRequest) -> CatalogReply {
        let told = request.settings ?? CatalogSettings()

        take(colors: told.colors)

        let changed = settings.taking(CatalogSettings(resumeClaude: told.resumeClaude))

        guard changed != settings else {
            return .done(id: request.id, revision: catalog.revision)
        }

        let path = file.place.settings
        let kept = FileManager.default.contents(atPath: path).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        var object = kept ?? [:]

        if let resume = told.resumeClaude {
            object[CatalogSettings.resumeClaudeKey] = resume
        }

        do {
            try JSONSerialization.data(withJSONObject: object, options: .sortedKeys).write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            log.error("The settings were not changed: \(path) could not be written (\(error))")

            return .cannotWrite(id: request.id)
        }

        settings.resumeClaude = changed.resumeClaude
        log.notice("The settings are now \(changed.resumesClaude ? "to" : "not to") bring Claude Code sessions back")

        return .done(id: request.id, revision: catalog.revision)
    }

    /// Takes the colors a Zutto told, and hands them to the holders when they are
    /// other ones. Colors that a session would not take are dropped.
    private func take(colors: WindowColors?) {
        guard let colors, colors != settings.colors else {
            return
        }

        guard colors.fitTheWire else {
            log.error("The colors told were dropped: a session would not take them")

            return
        }

        settings.colors = colors
        holding.restyle(with: colors)
    }
}
