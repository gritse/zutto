//
//  ThemeSetting.swift
//  Zutto
//

import Foundation

/// What a `theme` setting names: one theme, or one each for the light and the dark
/// appearance, as in `light:Name,dark:Other`.
nonisolated struct ThemeSetting: Equatable, Sendable {
    private static let light = "light:"
    private static let dark = "dark:"

    /// The value of the setting, as it is written.
    let value: String

    /// The theme for an appearance: the name after `dark:` or `light:`. A value that
    /// names none for that appearance, as a plain name does, is the name itself.
    func name(isDark: Bool) -> String {
        nameGiven(isDark: isDark) ?? value
    }

    /// The name after `dark:` or `light:`, or `nil` when the value names none so.
    func nameGiven(isDark: Bool) -> String? {
        let prefix = isDark ? Self.dark : Self.light

        for part in parts where part.hasPrefix(prefix) {
            return String(part.dropFirst(prefix.count))
        }

        return nil
    }

    /// The setting that names a theme for each appearance, or for one of them. `nil` for
    /// none.
    static func value(light: String?, dark: String?) -> String? {
        let parts = [light.map { Self.light + $0 }, dark.map { Self.dark + $0 }].compactMap(\.self)

        return parts.isEmpty ? nil : parts.joined(separator: ",")
    }

    /// Every theme the setting names, in the order it names them.
    var names: [String] {
        parts.map { part in
            for prefix in [Self.light, Self.dark] where part.hasPrefix(prefix) {
                return String(part.dropFirst(prefix.count))
            }

            return part
        }
    }

    /// The names between the commas, each still with its `light:` or `dark:`.
    private var parts: [String] {
        value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
