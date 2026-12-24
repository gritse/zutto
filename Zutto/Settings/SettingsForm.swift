//
//  SettingsForm.swift
//  Zutto
//

import Foundation

/// What the settings window shows of each setting: what the config gives, with the
/// changes that are not written yet laid over it.
nonisolated struct SettingsForm: Equatable, Sendable {
    /// The settings with the changes in them.
    let config: Config

    init(config: Config, drafts: [ConfigEdit]) {
        self.config = config.changed(by: drafts)
    }

    /// The value that counts, in the config's words: what the file gives, else the
    /// theme's, else the default as the table of settings has it.
    func value(_ key: String) -> String {
        config.string(key) ?? ConfigSetting.named(key)?.defaultValue ?? ""
    }

    /// Whether the config file gives any of the settings, also with a value that cannot
    /// be read: then it can be taken out.
    func isSet(_ keys: [String]) -> Bool {
        keys.contains { config.own[$0] != nil }
    }

    /// What the config file gives one of the settings that Zutto cannot read, so that
    /// the default counts.
    func unreadable(_ keys: [String]) -> String? {
        keys
            .compactMap(ConfigSetting.named)
            .lazy
            .compactMap { Config.unreadableValues(of: $0, in: config.own).first }
            .first
    }

    // MARK: A value as a control shows it

    /// The word among those a menu offers.
    func choice(_ key: String) -> String {
        value(key).lowercased()
    }

    func number(_ key: String) -> Double {
        Double(value(key)) ?? 0
    }

    /// Whether a setting has another value than the one that turns it off.
    func isOn(_ key: String, off: String) -> Bool {
        choice(key) != off
    }

    /// Whether the config gives the size the window opens at: both sides, or neither
    /// counts.
    var givesWindowSize: Bool { config.windowGrid != nil }

    var scrollMultiplier: ScrollMultiplier { config.scrollMultiplier }

    /// The programs that come back with their tabs, in the config's order.
    var programs: [String] { config.restoredPrograms }

    /// The fonts the config names, or the theme's, each once.
    var fonts: [String] {
        config.fontFamilies.reduce(into: []) { fonts, font in
            if !fonts.contains(font) {
                fonts.append(font)
            }
        }
    }

    /// The first of them, or `nil` for the one that comes with Zutto. Those after it are
    /// used while it is not installed.
    var font: String? {
        fonts.first.flatMap { SettingsChoices.has($0, among: [Config.bundledFontFamily]) ? nil : $0 }
    }

    /// The word the config gives for the sound of a reason, or of all of them, or `nil` for
    /// none. `default` for all of them says what no line says.
    func sound(for attention: Attention?) -> String? {
        let value = config.string(Attention.soundSetting(for: attention))

        return switch value?.lowercased() {
        case AttentionSound.silenceWord: AttentionSound.silenceWord
        case AttentionSound.ownWord: attention == nil ? nil : AttentionSound.ownWord
        default: value
        }
    }

    /// A share as a slider shows it: the one that is used, within its range.
    func share(_ key: String, in range: ClosedRange<Double>) -> Double {
        number(key).clamped(to: range)
    }

    /// What is wrong with what the config gives the settings of a row, or `nil`: a value
    /// that cannot be read, or a theme, a font or a sound that is not there.
    ///
    /// - Parameter choices: Those there are, or none before they were listed.
    func warning(_ row: SettingsRow, choices: SettingsChoices) -> LocalizedStringResource? {
        if let value = unreadable(row.keys) {
            return "The config says “\(value)”, which Zutto cannot read. Zutto’s own value counts."
        }

        switch row.control {
        case .theme:
            // A name with a path in it is not listed.
            let names = config.string(row.id).map { ThemeSetting(value: $0).names } ?? []
            let missing = names.first { !$0.contains("/") && !SettingsChoices.has($0, among: choices.themes) }

            return choices.themes.isEmpty ? nil : missing.map { "There is no theme “\($0)”." }

        case .font:
            guard let font, !choices.fonts.isEmpty, !SettingsChoices.has(font, among: choices.fonts) else {
                return nil
            }

            return "This Mac has no font “\(font)”. The next one the config names counts, or else Zutto’s own."

        case .sound(let attention):
            guard let sound = sound(for: attention), case .named(let name) = AttentionSound(sound), sound != AttentionSound.ownWord,
                  !choices.sounds.isEmpty, !SettingsChoices.has(name, among: choices.sounds)
            else {
                return nil
            }

            return "This Mac has no sound “\(name)”."

        default:
            return nil
        }
    }
}

private nonisolated extension Config {
    /// The settings as they are once the drafts are written. Only what a control can give
    /// step by step is a draft: a value, one of the 16 colours, and none of either.
    func changed(by drafts: [ConfigEdit]) -> Config {
        guard !drafts.isEmpty else {
            return self
        }

        var values = values
        var own = own

        /// What a theme gives a setting, whose values are before the config's own.
        func themes(_ key: String) -> [String] {
            (values[key] ?? []).dropLast(own[key]?.count ?? 0)
        }

        func add(_ key: String, _ value: String) {
            values[key, default: []].append(value)
            own[key, default: []].append(value)
        }

        for draft in drafts {
            switch draft {
            case .set(let key, let value):
                add(key, value)

            case .setPaletteColor(let index, let color?):
                add("palette", "\(index)=\(color)")

            case .reset(let key):
                values[key] = themes(key)
                own[key] = nil

            case .setPaletteColor(let index, nil):
                let others = (own["palette"] ?? []).filter { ConfigValueKind.paletteEntry($0)?.index != index }

                values["palette"] = themes("palette") + others
                own["palette"] = others.isEmpty ? nil : others

            // Not made step by step.
            case .setFonts, .setKeys:
                break
            }
        }

        return with(values: values, own: own)
    }
}
