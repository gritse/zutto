//
//  SettingsForm+LookEdits.swift
//  Zutto
//

import CoreGraphics

// What a new font, colour or sound changes in the config, as in
// `SettingsForm+Edits.swift`: the one that is shown changes nothing. So a well that
// shows a theme's colour, or a system colour, never writes it by itself.

nonisolated extension SettingsForm {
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

        return hex == colorHex(key, isDark: isDark) ? [] : edits(.set(key: key, value: hex), unless: .reset(key: key)) { $0.look(key) }
    }

    func edits(coloringPaletteEntry index: Int, with color: CGColor, isDark: Bool) -> [ConfigEdit] {
        let hex = ConfigColor.hex(color)

        guard hex != paletteHex(index, isDark: isDark) else {
            return []
        }

        return edits(.setPaletteColor(index: index, color: hex), unless: .setPaletteColor(index: index, color: nil)) { $0.paletteLook(index) }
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
