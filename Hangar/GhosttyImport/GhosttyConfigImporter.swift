//
//  GhosttyConfigImporter.swift
//  Hangar
//

import Foundation
import os

/// Copies Ghostty's settings from its config files into Hangar's `config`.
///
/// Ghostty reads several files, and a file can pull in others with `config-file`. The
/// copy is one file: every file's lines in the order Ghostty takes them up, the default
/// files first and the included ones after them.
/// Hangar uses every setting it understands and ignores the others, as it always does.
struct GhosttyConfigImporter: GhosttyConfigImporting {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "GhosttyImport")

    /// The key under which the question is remembered as asked.
    static let offeredKey = "ghosttyImportWasOffered"

    /// The folder holding Hangar's `config` and `themes`.
    let hangarDirectory: URL

    let ghostty: GhosttyConfigFiles

    /// Where the question is remembered as asked.
    let defaults: UserDefaults

    private var hangar: ConfigFolder { ConfigFolder(url: hangarDirectory) }

    var isAvailable: Bool {
        guard !defaults.bool(forKey: Self.offeredKey) else {
            return false
        }

        guard !FileManager.default.fileExists(atPath: hangar.config.path) else {
            return false
        }

        return !ghosttyLines().isEmpty
    }

    func rememberOffer() {
        defaults.set(true, forKey: Self.offeredKey)
    }

    func copy() throws(GhosttyImportError) {
        guard !FileManager.default.fileExists(atPath: hangar.config.path) else {
            throw .hangarConfigExists
        }

        let lines = ghosttyLines()

        guard !lines.isEmpty else {
            throw .nothingToCopy
        }

        do {
            try FileManager.default.createDirectory(at: hangar.url, withIntermediateDirectories: true)
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: hangar.config, options: .withoutOverwriting)
        } catch {
            throw .unwritable(reason: error.localizedDescription)
        }

        // The config is in place by now, so a theme that cannot be copied does not make
        // the copy a failure: Hangar reads the config, and falls back for that theme.
        copyThemes(named: Self.themeNames(in: lines))
    }

    // MARK: Themes

    /// The themes the config names with its last `theme` line.
    private static func themeNames(in lines: [String]) -> [String] {
        guard let theme = lines.compactMap(ConfigLine.init).last(where: { $0.key == "theme" }) else {
            return []
        }

        return ThemeSetting(value: theme.value).names
    }

    /// Copies the named themes that are files in Ghostty's own themes folder into
    /// Hangar's. A theme that comes with Ghostty is not there, and needs no copy: Hangar
    /// comes with the same collection. A theme Hangar already has is left as it is, and
    /// one that cannot be copied is named in the log.
    private func copyThemes(named names: [String]) {
        let themes = hangar.themes

        for name in names where !name.isEmpty && !name.contains("/") {
            let source = ghostty.themes.appending(path: name)
            let destination = themes.appending(path: name)

            guard FileManager.default.fileExists(atPath: source.path),
                  !FileManager.default.fileExists(atPath: destination.path)
            else {
                continue
            }

            do {
                try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: destination)
            } catch {
                Self.logger.warning("The theme \(name, privacy: .public) could not be copied: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
