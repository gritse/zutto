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

    /// How many files are read at most, however many `config-file` lines name more.
    private static let maxFiles = 64

    /// The folder holding Hangar's `config` and `themes`.
    let hangarDirectory: URL

    let ghostty: GhosttyConfigFiles

    /// Where the question is remembered as asked.
    let defaults: UserDefaults

    private var hangarConfig: URL { hangarDirectory.appending(path: "config") }

    var isAvailable: Bool {
        guard !defaults.bool(forKey: Self.offeredKey) else {
            return false
        }

        guard !FileManager.default.fileExists(atPath: hangarConfig.path) else {
            return false
        }

        return Self.hasSettings(ghosttyLines())
    }

    func rememberOffer() {
        defaults.set(true, forKey: Self.offeredKey)
    }

    func copy() throws(GhosttyImportError) {
        guard !FileManager.default.fileExists(atPath: hangarConfig.path) else {
            throw .hangarConfigExists
        }

        let lines = ghosttyLines()

        guard Self.hasSettings(lines) else {
            throw .nothingToCopy
        }

        do {
            try FileManager.default.createDirectory(at: hangarDirectory, withIntermediateDirectories: true)
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: hangarConfig, options: .withoutOverwriting)
        } catch {
            throw .unwritable(reason: error.localizedDescription)
        }

        // The config is in place by now, so a theme that cannot be copied does not make
        // the copy a failure: Hangar reads the config, and falls back for that theme.
        copyThemes(named: Self.themeNames(in: lines))
    }

    // MARK: Reading Ghostty's files

    /// The lines of every Ghostty config file that sets something, each file under a
    /// comment that says where its lines come from.
    ///
    /// The order is Ghostty's: every default file first, and then the files they pull
    /// in with `config-file`, in the order they are named, so that an included file
    /// still wins over a default file (`src/config/Config.zig` 4065-4071 at `4344d66`).
    /// A file that sets nothing, as the template Ghostty writes on its first launch, is
    /// left out, and so is a file that was read already, which ends a circle of files.
    private func ghosttyLines() -> [String] {
        var lines: [String] = []
        var files = ghostty.configs
        var read: Set<URL> = []
        var next = 0

        while next < files.count, next < Self.maxFiles {
            let file = files[next].standardizedFileURL

            next += 1

            guard read.insert(file).inserted, let (own, included) = Self.contents(of: file) else {
                continue
            }

            files += included

            if Self.hasSettings(own) {
                lines += ["# Copied from \(file.path)"] + own
            }
        }

        return lines
    }

    /// The lines of one file without its `config-file` lines, and the files those name.
    /// `nil` for a file that is missing or cannot be read.
    private static func contents(of file: URL) -> (lines: [String], included: [URL])? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return nil
        }

        var lines: [String] = []
        var included: [URL] = []

        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            guard let path = value(of: "config-file", in: String(line)) else {
                lines.append(String(line))

                continue
            }

            if let url = includedFile(path, from: file) {
                included.append(url)
            }
        }

        return (lines, included)
    }

    /// The file a `config-file` value names. A leading `?` marks a file that may be
    /// missing, and a relative path starts at the folder of the file that names it.
    private static func includedFile(_ value: String, from file: URL) -> URL? {
        var path = value

        if path.hasPrefix("?") {
            path.removeFirst()
        }

        guard !path.isEmpty else {
            return nil
        }

        let expanded = (path as NSString).expandingTildeInPath

        return URL(fileURLWithPath: expanded, relativeTo: file.deletingLastPathComponent()).standardizedFileURL
    }

    /// The value of `key = value` in a line, without quotes around it, or `nil` when the
    /// line sets another key, is a comment or is blank.
    private static func value(of key: String, in line: String) -> String? {
        let line = line.trimmingCharacters(in: .whitespaces)

        guard !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else {
            return nil
        }

        guard line[..<separator].trimmingCharacters(in: .whitespaces) == key else {
            return nil
        }

        return line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces).withoutSurroundingQuotes
    }

    /// Whether any of the lines sets something. A file of comments is nothing to copy.
    private static func hasSettings(_ lines: [String]) -> Bool {
        lines.contains { line in
            let line = line.trimmingCharacters(in: .whitespaces)

            return !line.isEmpty && !line.hasPrefix("#") && line.contains("=")
        }
    }

    // MARK: Themes

    /// The themes the config names with its last `theme` line: one name, or one each for
    /// the light and the dark appearance, as in `light:Name,dark:Other`.
    private static func themeNames(in lines: [String]) -> [String] {
        guard let theme = lines.compactMap({ value(of: "theme", in: $0) }).last else {
            return []
        }

        return theme.split(separator: ",").map { part in
            let name = part.trimmingCharacters(in: .whitespaces)

            for prefix in ["light:", "dark:"] where name.hasPrefix(prefix) {
                return String(name.dropFirst(prefix.count))
            }

            return name
        }
    }

    /// Copies the named themes that are files in Ghostty's own themes folder into
    /// Hangar's. A theme that comes with Ghostty is not there, and needs no copy: Hangar
    /// comes with the same collection. A theme Hangar already has is left as it is, and
    /// one that cannot be copied is named in the log.
    private func copyThemes(named names: [String]) {
        let themes = hangarDirectory.appending(path: "themes")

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
