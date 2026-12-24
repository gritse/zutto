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
// or cannot be read is the settings as they are when never told (on, and no program
// that comes back with its tab), and one that cannot be read is written anew at the
// next tell.
//
// The programs that come back with their tabs (`restore_programs`) are kept as the
// names they can be (`CatalogLimits.kept(programs:)`), from a tell and from the file
// alike. A tell without the list leaves it as it was, and one with an empty list
// takes it away.
//
// The colors in effect (`CatalogSettings.colors`) are not written into that file:
// they are kept in one of their own (`CatalogKeeper+Colors.swift`).

extension CatalogKeeper {
    /// The settings in their file, or those never told.
    static func readSettings(at path: String, log: SessionLog) -> CatalogSettings {
        guard let data = FileManager.default.contents(atPath: path) else {
            return CatalogSettings()
        }

        guard var settings = try? JSONDecoder().decode(CatalogSettings.self, from: data) else {
            log.error("The settings in \(path) cannot be read: they are taken as never told")

            return CatalogSettings()
        }

        settings.restorePrograms = settings.restorePrograms.map(CatalogLimits.kept(programs:))

        return settings
    }

    /// Takes what a `settings` request tells, and writes it when it changes
    /// anything: done, or 74 when the file did not take it, which then changes
    /// nothing. What it tells is put into the file's object, a setting as it is and
    /// the list of programs as it is kept (`CatalogLimits.kept(programs:)`), beside
    /// what the object has: a setting this agent does not know, which a newer one
    /// wrote, stays.
    func take(settingsOf request: CatalogRequest) -> CatalogReply {
        let told = request.settings ?? CatalogSettings()

        take(colors: told.colors)

        let programs = told.restorePrograms.map(CatalogLimits.kept(programs:))
        let changed = settings.taking(
            CatalogSettings(resumeClaude: told.resumeClaude, shellIntegration: told.shellIntegration, restorePrograms: programs)
        )

        guard changed != settings else {
            return .done(id: request.id, revision: catalog.revision)
        }

        let path = file.place.settings
        let kept = FileManager.default.contents(atPath: path).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        var object = kept ?? [:]

        if let resume = told.resumeClaude {
            object[CatalogSettings.resumeClaudeKey] = resume
        }

        if let integration = told.shellIntegration {
            object[CatalogSettings.shellIntegrationKey] = integration
        }

        if let programs {
            object[CatalogSettings.restoreProgramsKey] = programs
        }

        do {
            try JSONSerialization.data(withJSONObject: object, options: .sortedKeys).write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            log.error("The settings were not changed: \(path) could not be written (\(error))")

            return .cannotWrite(id: request.id)
        }

        settings.resumeClaude = changed.resumeClaude
        settings.shellIntegration = changed.shellIntegration

        // With another list, what is in front of each session is read anew.
        if settings.restorePrograms != changed.restorePrograms {
            reports.programsSeen = [:]
        }

        settings.restorePrograms = changed.restorePrograms

        let listed = changed.restoredPrograms.isEmpty ? "no programs" : changed.restoredPrograms.joined(separator: ", ")

        log.notice("The settings are now \(changed.resumesClaude ? "to" : "not to") bring Claude Code sessions back, \(changed.integratesShells ? "to" : "not to") start shells with the script that names their tabs, and to bring back \(listed)")

        return .done(id: request.id, revision: catalog.revision)
    }

    /// The folder a holder writes the scripts of the shell integration under and has
    /// its shell read them from, beside the catalog, or `nil` while the settings say
    /// that shells are started as they are, and for a catalog that has no such folder
    /// to name (`CatalogPlace.shellIntegration`): what a new shell of a session is
    /// handed (`HolderShell.integration`), whoever starts it and why.
    var shellIntegrationFolder: String? {
        settings.integratesShells ? file.place.shellIntegration : nil
    }
}
