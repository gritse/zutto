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
        ThemeChoice(config.string("theme"))
    }

    /// - Parameter isDark: The appearance in use, whose theme stays when there is to be
    ///   one for both.
    func edits(choosing theme: ThemeChoice, isDark: Bool) -> [ConfigEdit] {
        guard theme != self.theme, let value = theme.value(isDark: isDark) else {
            return []
        }

        // A comma in a name would end it.
        if theme.followsAppearance, ThemeChoice(value) != theme {
            return []
        }

        return [.set(key: "theme", value: value)]
    }

    /// No fonts are as none in the config, but for those of the theme, which would come
    /// back: an empty value keeps them away.
    func edits(listing fonts: [String]) -> [ConfigEdit] {
        guard fonts != self.fonts else {
            return []
        }

        return [.setFonts(fonts.isEmpty && !isSet(["font-family"]) ? [""] : fonts)]
    }

    func edits(coloring key: String, with color: CGColor, isDark: Bool) -> [ConfigEdit] {
        let hex = ConfigColor.hex(color)

        return hex == colorHex(key, isDark: isDark) ? [] : [.set(key: key, value: hex)]
    }

    func edits(coloringPaletteEntry index: Int, with color: CGColor, isDark: Bool) -> [ConfigEdit] {
        let hex = ConfigColor.hex(color)

        return hex == paletteHex(index, isDark: isDark) ? [] : [.setPaletteColor(index: index, color: hex)]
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

        return [.set(key: key, value: ConfigNumber.text((share.clamped(to: range) * 100).rounded() / 100))]
    }
}
