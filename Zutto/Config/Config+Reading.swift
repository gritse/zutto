//
//  Config+Reading.swift
//  Zutto
//

import Foundation

// Reading the values of the config through the table of settings (`ConfigSetting`): a
// value its setting does not take is no value, and the setting keeps its default. A key
// that is not in the table is a mistake in Zutto's code, which stops it at once rather
// than reading a setting nobody can look up.

nonisolated extension Config {
    // MARK: Values that could not be read

    /// The settings with a value this version does not understand, as `key = value`, in
    /// the order of the table of settings. Each of them keeps its default, and the
    /// loader names them in the log, so that a typo such as `font-thicken = flase` does
    /// not pass unnoticed. A setting given once counts with its last value, one that
    /// repeats with every value, but for `keybind`, whose lines `Keybindings` names.
    var unreadableSettings: [String] {
        var unreadable: [String] = []

        for setting in ConfigSetting.all where setting.key != "keybind" {
            for value in Self.unreadableValues(of: setting, in: values) {
                unreadable.append("\(setting.key) = \(value)")
            }
        }

        return unreadable
    }

    /// The values that count for a setting, among those given for each key, and are none
    /// it takes: the last one, or each of them for a setting that repeats.
    static func unreadableValues(of setting: ConfigSetting, in values: [String: [String]]) -> [String] {
        let given = values[setting.key] ?? []
        let counted = setting.repeats ? given : given.suffix(1)

        return counted.filter { !setting.accepts($0) }
    }

    /// The keys given that Zutto has no setting for, in alphabetical order.
    var unknownKeys: [String] {
        values.keys.filter { ConfigSetting.named($0) == nil }.sorted()
    }

    // MARK: Reading values

    /// Every value given for a key that repeats that its setting takes, in order.
    func strings(_ key: String) -> [String] {
        let setting = Self.setting(key)

        return (values[key] ?? []).filter(setting.accepts)
    }

    /// The value of a key that is given once: the last one, when it is given more often.
    /// `nil` when it is not given, is empty, or is a value its setting does not take.
    func string(_ key: String) -> String? {
        let setting = Self.setting(key)

        guard let value = values[key]?.last, !value.isEmpty, setting.accepts(value) else {
            return nil
        }

        return value
    }

    /// A setting that is on or off. It has its default from the table of settings when it
    /// is not given or cannot be read.
    func bool(_ key: String) -> Bool {
        if let value = string(key).flatMap(Self.bool) {
            return value
        }

        return Self.setting(key).defaultValue == "true"
    }

    /// A setting that is one of a few words, in lower case. It has its default from the
    /// table of settings when it is not given or cannot be read.
    func choice(_ key: String) -> String {
        string(key)?.lowercased() ?? Self.setting(key).defaultValue
    }

    func number(_ key: String) -> CGFloat? {
        guard let text = string(key), let number = Double(text) else {
            return nil
        }

        return CGFloat(number)
    }

    /// Reads `true` or `false`, in any letter case. Anything else is not a value.
    private static func bool(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    /// The setting of a key Zutto reads. Every key it reads is in the table.
    private static func setting(_ key: String) -> ConfigSetting {
        guard let setting = ConfigSetting.named(key) else {
            preconditionFailure("Zutto reads \(key), which is not in the table of settings (ConfigSetting.all)")
        }

        return setting
    }
}
