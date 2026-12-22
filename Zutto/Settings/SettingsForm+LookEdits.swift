//
//  SettingsForm+LookEdits.swift
//  Zutto
//

import AppKit

// What a new theme, font, colour or sound changes in the config, as in
// `SettingsForm+Edits.swift`: the one that is shown changes nothing. So a well that
// shows a theme's colour, or a system colour, never writes it by itself.

nonisolated extension SettingsForm {
    var theme: ThemeChoice {
        ThemeChoice(config.string("theme"))
    }

    /// - Parameter isDark: The appearance in use, whose theme stays when there is to be
    ///   one for both.
    func edits(choosing theme: ThemeChoice, isDark: Bool) -> [ConfigEdit] {
        guard theme != self.theme, let value = theme.value(isDark: isDark) else {
            return []
        }

        return [.set(key: "theme", value: value)]
    }

    func edits(listing fonts: [String]) -> [ConfigEdit] {
        fonts == self.fonts ? [] : [.setFonts(fonts)]
    }

    func edits(coloring key: String, with color: NSColor, isDark: Bool) -> [ConfigEdit] {
        let hex = ConfigColor.hex(color)

        return hex == colorHex(key, isDark: isDark) ? [] : [.set(key: key, value: hex)]
    }

    func edits(coloringPaletteEntry index: Int, with color: NSColor, isDark: Bool) -> [ConfigEdit] {
        let hex = ConfigColor.hex(color)

        return hex == paletteHex(index, isDark: isDark) ? [] : [.setPaletteColor(index: index, color: hex)]
    }

    /// - Parameters:
    ///   - sound: The config's word for the sound, or `nil` for none given.
    ///   - attention: The reason it is for, or `nil` for all of them.
    func edits(sounding sound: String?, for attention: Attention?) -> [ConfigEdit] {
        guard sound != self.sound(for: attention) else {
            return []
        }

        let key = attention?.soundSetting ?? "attention-sound"

        return [sound.map { .set(key: key, value: $0) } ?? .reset(key: key)]
    }
}
