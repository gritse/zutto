//
//  SettingsForm+Colors.swift
//  Zutto
//

import AppKit

// The colours the settings window shows. A well always has one: what the config or the
// theme gives, or else what a terminal is drawn with, a system colour among them, as it
// is in the appearance a terminal is drawn in.

nonisolated extension SettingsForm {
    /// The colour of a setting, as `#rrggbb`, on a Mac in the light or the dark appearance.
    func colorHex(_ key: String, isDark: Bool) -> String {
        hex(isDark: isDark) { config.drawnColor(of: key) }
    }

    /// One of the 16 colours, as `#rrggbb`.
    func paletteHex(_ index: Int, isDark: Bool) -> String {
        hex(isDark: isDark) { config.paletteColor(index) }
    }

    /// Where a colour that the config does not change comes from, or `nil` for one it does.
    func origin(of key: String) -> LocalizedStringResource? {
        let given = changed(by: [.reset(key: key)])

        guard unreadable([key]) == nil, look(key) == given.look(key), !(hasTwoThemes && isSet([key])) else {
            return nil
        }

        return given.config.string(key) == nil ? "Default" : "From the theme"
    }

    private func hex(isDark: Bool, _ color: () -> NSColor) -> String {
        var hex = ""

        // A system colour is what it is in the drawing appearance: the one that goes with
        // the background the config gives, or else the Mac's.
        NSAppearance(named: config.isBackgroundDark ?? isDark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            hex = ConfigColor.hex(color().cgColor)
        }

        return hex
    }
}
