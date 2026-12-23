//
//  SettingsForm+LookEdits.swift
//  Zutto
//

import CoreGraphics

// What a new theme, font, colour or sound changes in the config, as in
// `SettingsForm+Edits.swift`: the one that is shown changes nothing. So a well that
// shows a theme's colour, or a system colour, never writes it by itself.

nonisolated extension SettingsForm {
    var theme: ThemeChoice {
        ThemeChoice(themeSetting)
    }

    /// The setting as it is written, or `nil` for none.
    var themeSetting: String? {
        config.string("theme")
    }

    /// Whether the config names a theme for each appearance, and not the same. Then the
    /// theme shown is one of two, and a colour as it has it may be another in the other.
    var hasTwoThemes: Bool {
        theme.followsAppearance && theme.light != theme.dark
    }

    /// - Parameter isDark: The Mac's appearance, whose theme stays when there is to be one
    ///   for both.
    func edits(choosing theme: ThemeChoice, isDark: Bool) -> [ConfigEdit] {
        guard theme != self.theme else {
            return []
        }

        guard let value = theme.value(isDark: isDark) else {
            return [.reset(key: "theme")]
        }

        // A comma in a name would end it.
        if theme.followsAppearance, ThemeChoice(value) != theme {
            return []
        }

        return [.set(key: "theme", value: value)]
    }

    /// The person went through the themes and wants none of them: the setting is as it was,
    /// to the letter.
    func edits(puttingBackTheme setting: String?) -> [ConfigEdit] {
        setting == themeSetting ? [] : [setting.map { .set(key: "theme", value: $0) } ?? .reset(key: "theme")]
    }

    /// A font was chosen, or the one that comes with Zutto with `nil`. It takes the place of
    /// the first one the config names, and those after it stay. Zutto's own takes them all
    /// out; an empty line keeps away a theme's, which would count then.
    func edits(choosing font: String?) -> [ConfigEdit] {
        guard font != self.font else {
            return []
        }

        let isSet = isSet(["font-family"])

        guard let font else {
            return [isSet ? .reset(key: "font-family") : .setFonts([""])]
        }

        return [.setFonts([font] + (isSet ? fonts.dropFirst().filter { $0 != font } : []))]
    }

    func edits(coloring key: String, with color: CGColor, isDark: Bool) -> [ConfigEdit] {
        let hex = ConfigColor.hex(color)

        guard hex != colorHex(key, isDark: isDark) else {
            return []
        }

        let edit = ConfigEdit.set(key: key, value: hex)

        return hasTwoThemes ? [edit] : edits(edit, unless: .reset(key: key)) { $0.look(key) }
    }

    func edits(coloringPaletteEntry index: Int, with color: CGColor, isDark: Bool) -> [ConfigEdit] {
        let hex = ConfigColor.hex(color)

        guard hex != paletteHex(index, isDark: isDark) else {
            return []
        }

        let edit = ConfigEdit.setPaletteColor(index: index, color: hex)

        return hasTwoThemes ? [edit] : edits(edit, unless: .setPaletteColor(index: index, color: nil)) { $0.paletteLook(index) }
    }

    /// - Parameters:
    ///   - word: The config's word for the sound, or `nil` for none given.
    ///   - attention: The reason it is for, or `nil` for all of them.
    func edits(sounding word: String?, for attention: Attention?) -> [ConfigEdit] {
        guard word != sound(for: attention) else {
            return []
        }

        let key = Attention.soundSetting(for: attention)

        return [word.map { .set(key: key, value: $0) } ?? .reset(key: key)]
    }

    /// The sound a word stands for, which the person hears as they choose it: without one
    /// a reason has the sound for all of them. That one is heard as a program that needs
    /// input is, where it is Zutto's own, which differs by the reason.
    func sound(chosen word: String?, for attention: Attention?) -> AttentionSound? {
        let word = word ?? (attention == nil ? nil : sound(for: nil))

        guard let word, word != AttentionSound.ownWord else {
            return (attention ?? .needsInput).defaultSound
        }

        return AttentionSound(word)
    }

    /// A share was slid to. It is written in whole percents.
    func edits(sharing share: Double, for key: String, in range: ClosedRange<Double>) -> [ConfigEdit] {
        guard share != self.share(key, in: range) else {
            return []
        }

        let value = ConfigNumber.text((share.clamped(to: range) * 100).rounded() / 100)

        return edits(.set(key: key, value: value), unless: .reset(key: key)) { $0.share(key, in: range) }
    }
}
