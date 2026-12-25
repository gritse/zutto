//
//  FileConfigLoader.swift
//  Zutto
//

import Foundation
import os

/// Loads settings from a `config` file in Ghostty's `key = value` format, changes
/// them there, and opens it for editing.
///
/// A `theme` setting names a file in the `themes` folder next to it, written in the
/// same format, or else one of the themes that come with the app. The config file
/// overrides what the theme sets, and its own `font-family` list replaces the theme's.
/// What is below the settings reference's marker is not read.
struct FileConfigLoader: ConfigLoading {
    private static let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Config")

    /// What the log was told already in this run: each warning is said once, not at
    /// every load.
    private static var logged: Set<String> = []

    /// The folder holding `config` and `themes`. The app takes it from `StorageLocations`.
    let directory: URL

    /// The folder of the themes that come with the app, or `nil` when it comes with none.
    /// A theme in the person's own `themes` folder wins over one of the same name here.
    var bundledThemes: URL?

    /// What opens the config in the person's editor.
    var opener = ConfigFileOpener.live

    private var folder: ConfigFolder { ConfigFolder(url: directory) }

    func load(isDark: Bool) -> Config {
        guard let main = Self.read(folder.config) else {
            Self.logOnce("The config is there and could not be read: the settings stay as they were")

            return .unread
        }

        var themed: [String: [String]] = [:]

        if let theme = main["theme"]?.last {
            let setting = ThemeSetting(value: theme)
            let name = setting.name(isDark: isDark)

            themed = Self.read(themeFile(named: name)) ?? [:]

            // With `dark:` alone there is none for the light appearance, and none is missing.
            if setting.names.contains(name), !ConfigThemes(own: folder.themes, bundled: bundledThemes).contains(name) {
                Self.logOnce("Ignored a theme that is not there: \(name)")
            }
        }

        if main["font-family"] != nil {
            themed["font-family"] = nil
        }

        let config = Config(values: themed.merging(main) { $0 + $1 }, own: main)

        Self.logWhatWasIgnored(in: config, fontFamilies: main["font-family"]?.count ?? 0)

        return config
    }

    func openForEditing() async throws(ConfigFileError) {
        try await opener.open(try fileToEdit())
    }

    /// The config file, with the default config written there first when there is none.
    func fileToEdit() throws(ConfigFileError) -> URL {
        try DefaultConfig.writeIfMissing(to: folder.config)

        return folder.config
    }

    func edit(_ edits: [ConfigEdit]) throws(ConfigFileError) {
        try ConfigFile.edit(folder.config, edits)
    }

    func themeNames() -> [String] {
        ConfigThemes(own: folder.themes, bundled: bundledThemes).names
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

    /// Reads the lines that set something, above the settings reference, and gathers the
    /// values each key is given, in the order they are written. A missing file reads as
    /// empty, and bytes that are not UTF-8 as U+FFFD (`ConfigText`). `nil` for a file
    /// that is there and cannot be read, also a link to one that is not there, as to a
    /// drive that is not connected yet: that is no empty config.
    private static func read(_ file: URL) -> [String: [String]]? {
        guard let data = try? Data(contentsOf: file) else {
            // The link itself is asked, not what it leads to.
            let isThere = (try? FileManager.default.attributesOfItem(atPath: file.path)) != nil

            return isThere ? nil : [:]
        }

        let text = ConfigText.decode(data)

        var values: [String: [String]] = [:]

        for line in ConfigReference.linesAbove(in: text) {
            guard let line = ConfigLine(line) else {
                continue
            }

            values[line.key, default: []].append(line.value)
        }

        return values
    }

    // MARK: The log

    /// Names in the log, once in a run each, what else the config gives that is not used,
    /// and that several `font-family` lines are fallbacks now.
    private static func logWhatWasIgnored(in config: Config, fontFamilies: Int) {
        for line in config.keybindings.unreadable {
            logOnce("Ignored a keybind line that could not be read: \(line)")
        }

        for setting in config.unreadableSettings {
            logOnce("Ignored a setting whose value could not be read: \(setting)")
        }

        for key in config.unknownKeys {
            logOnce("Ignored a setting Zutto does not have: \(key)")
        }

        if fontFamilies > 1 {
            logOnce("The config has \(fontFamilies) font-family lines: the first font that is installed is used, the others are fallbacks. Before, the last line was used.")
        }
    }

    private static func logOnce(_ message: String) {
        guard logged.insert(message).inserted else {
            return
        }

        logger.warning("\(message, privacy: .public)")
    }
}
