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

    /// The fonts the config names, or the theme's, each once.
    var fonts: [String] {
        config.fontFamilies.reduce(into: []) { fonts, font in
            if !fonts.contains(font) {
                fonts.append(font)
            }
        }
    }

    /// The word the config gives for the sound of a reason, or of all of them, or `nil` for
    /// none. `default` for all of them says what no line says.
    func sound(for attention: Attention?) -> String? {
        let value = config.string(attention?.soundSetting ?? "attention-sound")

        return switch value?.lowercased() {
        case "none": "none"
        case "default": attention == nil ? nil : "default"
        default: value
        }
    }

    /// What is wrong with what the config gives the settings of a row, or `nil`: a value
    /// that cannot be read, or a theme that is not there.
    ///
    /// - Parameter themes: The themes there are, or none before they were listed.
    func warning(_ keys: [String], themes: [String]) -> LocalizedStringResource? {
        if let value = unreadable(keys) {
            return "The config says “\(value)”, which Zutto cannot read. Zutto’s own value counts."
        }

        guard keys == ["theme"], !themes.isEmpty, let theme = config.string("theme") else {
            return nil
        }

        // A name with a path in it is not listed.
        let missing = ThemeSetting(value: theme).names.first { !$0.contains("/") && !themes.contains($0) }

        return missing.map { "There is no theme “\($0)”." }
    }
}

private nonisolated extension Config {
    /// The settings as they are once the drafts are written. Only what a control can give
    /// step by step is a draft: a value, and one of the 16 colours.
    func changed(by drafts: [ConfigEdit]) -> Config {
        guard !drafts.isEmpty else {
            return self
        }

        var values = values
        var own = own

        for draft in drafts {
            let line: (key: String, value: String)? = switch draft {
            case .set(let key, let value): (key, value)
            case .setPaletteColor(let index, let color?): ("palette", "\(index)=\(color)")
            default: nil
            }

            if let line {
                values[line.key, default: []].append(line.value)
                own[line.key, default: []].append(line.value)
            }
        }

        return Config(values: values, own: own)
    }
}
