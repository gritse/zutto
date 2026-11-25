//
//  FileConfigLoader.swift
//  Hangar
//

import Foundation
import os

/// Loads settings from a `config` file in Ghostty's `key = value` format.
///
/// A `theme` setting names a file in the `themes` folder next to it, written in the
/// same format. The config file overrides what the theme sets.
struct FileConfigLoader: ConfigLoading {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Config")

    /// The folder holding `config` and `themes`.
    var directory = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/hangar")

    func load(isDark: Bool) -> Config {
        let main = Self.read(directory.appending(path: "config"))

        var themed: [String: [String]] = [:]

        if let theme = main["theme"]?.last {
            let name = Self.themeName(theme, isDark: isDark)

            themed = Self.read(directory.appending(path: "themes").appending(path: name))
        }

        let config = Config(values: themed.merging(main) { $0 + $1 })

        for line in config.keybindings.unreadable {
            Self.logger.warning("Ignored a keybind line that could not be read: \(line, privacy: .public)")
        }

        for setting in config.unreadableSettings {
            Self.logger.warning("Ignored a setting whose value could not be read: \(setting, privacy: .public)")
        }

        return config
    }

    /// Picks the name for the appearance out of `light:Name,dark:Other`; a plain name is used as is.
    private static func themeName(_ value: String, isDark: Bool) -> String {
        let prefix = isDark ? "dark:" : "light:"

        for part in value.split(separator: ",") {
            let name = part.trimmingCharacters(in: .whitespaces)

            if name.hasPrefix(prefix) {
                return String(name.dropFirst(prefix.count))
            }
        }

        return value
    }

    /// Reads `key = value` lines, skipping blank lines and `#` comments. A missing file reads as empty.
    private static func read(_ file: URL) -> [String: [String]] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return [:]
        }

        var values: [String: [String]] = [:]

        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)

            guard !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else {
                continue
            }

            let key = line[..<separator].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)

            values[key, default: []].append(value)
        }

        return values
    }
}
