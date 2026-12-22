//
//  SettingsForm+Colors.swift
//  Zutto
//

import AppKit

// The colours the settings window shows. A well always has one: what the config or the
// theme gives, or else what a terminal is drawn with, a system colour among them, as it
// is in the appearance the app shows.

nonisolated extension SettingsForm {
    /// The colour of a setting, as `#rrggbb`.
    func colorHex(_ key: String, isDark: Bool) -> String {
        Self.hex(isDark: isDark) { config.drawnColor(of: key) }
    }

    /// One of the 16 colours, as `#rrggbb`.
    func paletteHex(_ index: Int, isDark: Bool) -> String {
        Self.hex(isDark: isDark) { config.paletteColor(index) }
    }

    /// Where a colour that the config does not give comes from, or `nil` for one it gives.
    func origin(of key: String) -> LocalizedStringResource? {
        guard !isSet([key]) else {
            return nil
        }

        return config.string(key) == nil ? "Default" : "From the theme"
    }

    /// Whether the config gives this one of the 16 colours.
    func isPaletteColorSet(_ index: Int) -> Bool {
        (config.own["palette"] ?? []).contains { ConfigValueKind.paletteEntry($0)?.index == index }
    }

    private static func hex(isDark: Bool, _ color: () -> NSColor) -> String {
        var hex = ""

        // A system colour is what it is in the drawing appearance.
        NSAppearance(named: isDark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            hex = ConfigColor.hex(color().cgColor)
        }

        return hex
    }
}
