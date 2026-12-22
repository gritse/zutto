//
//  SettingsForm.swift
//  Zutto
//

/// What the settings window shows of each setting: what the config gives, with the
/// changes that are not written yet laid over it.
nonisolated struct SettingsForm: Equatable, Sendable {
    let config: Config
    let drafts: [ConfigEdit]

    /// The value that counts, in the config's words: what the file gives, else the
    /// theme's, else the default as the table of settings has it.
    func value(_ key: String) -> String {
        draft(key) ?? config.string(key) ?? ConfigSetting.named(key)?.defaultValue ?? ""
    }

    /// Whether the config file gives any of the settings, also with a value that cannot
    /// be read: then it can be taken out.
    func isSet(_ keys: [String]) -> Bool {
        keys.contains { config.own[$0] != nil || draft($0) != nil }
    }

    /// What the config file gives one of the settings that Zutto cannot read, so that
    /// the default counts.
    func unreadable(_ keys: [String]) -> String? {
        keys
            .filter { draft($0) == nil }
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

    /// The number a setting takes for one that was typed: within the range, and whole
    /// where the setting is.
    static func number(_ typed: Double, for key: String, in range: ClosedRange<Double>) -> Double {
        let number = typed.clamped(to: range)

        if case .wholeNumber = ConfigSetting.named(key)?.kind {
            return number.rounded()
        }

        return number
    }

    private func draft(_ key: String) -> String? {
        for case .set(key, let value) in drafts {
            return value
        }

        return nil
    }
}
