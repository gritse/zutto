//
//  CatalogKeeper+Settings.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

// The settings of the Hangar on this Mac (`CatalogSettings`), which it tells the agent
// at every connection and whenever they change, for what the agent does with nobody
// asking: they are kept in a file of their own beside the catalog
// (`CatalogPlace.settings`), not in it, so that they are no change of the catalog and
// an agent that does not know them leaves them as they are. A file that is missing
// or cannot be read is the settings as they are when never told.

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
    /// nothing.
    func take(settingsOf request: CatalogRequest) -> CatalogReply {
        let changed = settings.taking(request.settings ?? CatalogSettings())

        guard changed != settings else {
            return .done(id: request.id, revision: catalog.revision)
        }

        let encoder = JSONEncoder()

        encoder.outputFormatting = .sortedKeys

        do {
            try encoder.encode(changed).write(to: URL(fileURLWithPath: file.place.settings), options: .atomic)
        } catch {
            log.error("The settings were not changed: \(file.place.settings) could not be written (\(error))")

            return .cannotWrite(id: request.id)
        }

        settings = changed
        log.notice("The settings are now \(changed.resumesClaude ? "to" : "not to") bring Claude Code sessions back")

        return .done(id: request.id, revision: catalog.revision)
    }
}
