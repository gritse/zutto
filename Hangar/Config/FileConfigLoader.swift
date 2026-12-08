//
//  FileConfigLoader.swift
//  Hangar
//

import Foundation
import os

/// Loads settings from a `config` file in Ghostty's `key = value` format.
///
/// A `theme` setting names a file in the `themes` folder next to it, written in the
/// same format, or else one of the themes that come with the app. The config file
/// overrides what the theme sets.
struct FileConfigLoader: ConfigLoading {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Config")

    /// The folder holding `config` and `themes`. The app takes it from `StorageLocations`.
    let directory: URL

    /// The folder of the themes that come with the app, or `nil` when it comes with none.
    /// A theme in the person's own `themes` folder wins over one of the same name here.
    var bundledThemes: URL?

    private var folder: ConfigFolder { ConfigFolder(url: directory) }

    func load(isDark: Bool) -> Config {
        let main = Self.read(folder.config)

        var themed: [String: [String]] = [:]

        if let theme = main["theme"]?.last {
            let name = ThemeSetting(value: theme).name(isDark: isDark)

            themed = Self.read(themeFile(named: name))
        }

        let config = Config(values: themed.merging(main) { $0 + $1 })

        for line in config.keybindings.unreadable {
            Self.logger.warning("Ignored a keybind line that could not be read: \(line, privacy: .public)")
        }

        for setting in config.unreadableSettings {
            Self.logger.warning("Ignored a setting whose value could not be read: \(setting, privacy: .public)")
        }

        for key in config.unknownKeys {
            Self.logger.warning("Ignored a setting Hangar does not have: \(key, privacy: .public)")
        }

        return config
    }

    func openForEditing() {
        do {
            ConfigFileOpener.open(try fileToEdit())
        } catch {
            Self.logger.error("The default config could not be written: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The config file, with the default config written there first when there is none.
    func fileToEdit() throws -> URL {
        try DefaultConfig.writeIfMissing(to: folder.config)

        return folder.config
    }

    /// The file of a theme: the person's own, or else the one that comes with the app.
    /// A name with a path in it is looked for in the person's folder only.
    private func themeFile(named name: String) -> URL {
        let own = folder.themes.appending(path: name)

        guard let bundledThemes, !name.contains("/"), !FileManager.default.fileExists(atPath: own.path) else {
            return own
        }

        return bundledThemes.appending(path: name)
    }

    /// Reads the lines that set something, and gathers the values each key is given, in
    /// the order they are written. A missing file reads as empty.
    private static func read(_ file: URL) -> [String: [String]] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return [:]
        }

        var values: [String: [String]] = [:]

        for line in text.split(whereSeparator: \.isNewline) {
            guard let line = ConfigLine(line) else {
                continue
            }

            values[line.key, default: []].append(line.value)
        }

        return values
    }
}
