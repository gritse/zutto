//
//  KeyStroke.swift
//  Zutto
//

import Foundation

/// A key pressed together with modifier keys: what a `keybind` line binds.
nonisolated struct KeyStroke: Hashable, Sendable {
    nonisolated struct Modifiers: OptionSet, Hashable, Sendable {
        let rawValue: Int

        static let command = Modifiers(rawValue: 1 << 0)
        static let shift = Modifiers(rawValue: 1 << 1)
        static let control = Modifiers(rawValue: 1 << 2)
        static let option = Modifiers(rawValue: 1 << 3)

        /// Reads a modifier name in lowercase, under any of the names Ghostty accepts.
        init?(configName name: String) {
            switch name {
            case "cmd", "command", "super": self = .command
            case "shift": self = .shift
            case "ctrl", "control": self = .control
            case "alt", "opt", "option": self = .option
            default: return nil
            }
        }

        init(rawValue: Int) {
            self.rawValue = rawValue
        }
    }

    var key: Key
    var modifiers: Modifiers

    init(_ key: Key, modifiers: Modifiers) {
        self.key = key
        self.modifiers = modifiers
    }

    /// Whether Command, Control or Option is part of it. A command needs one of them
    /// on its key, as menu items do.
    var hasCommandModifier: Bool {
        !modifiers.isDisjoint(with: [.command, .control, .option])
    }

    /// Whether pressing it is plain typing: a key with no modifier, or a character with
    /// only Shift. Such a stroke cannot be bound, or the shell would never get the key.
    var isTyping: Bool {
        if modifiers.isEmpty {
            return true
        }

        guard case .character = key else {
            return false
        }

        return modifiers == .shift
    }

    /// The part of a `keybind` line before the `=` that reads as this stroke, as Zutto's
    /// own defaults are written.
    var configTrigger: String {
        let names: [(Modifiers, String)] = [(.command, "cmd"), (.control, "ctrl"), (.option, "alt"), (.shift, "shift")]

        return (names.filter { modifiers.contains($0.0) }.map(\.1) + [key.configName]).joined(separator: "+")
    }

    /// Reads the part of a `keybind` line before the `=`, such as `cmd+shift+]`:
    /// modifiers and one key, joined by `+`, in any letter case.
    init?(trigger: String) {
        let trigger = trigger.trimmingCharacters(in: .whitespaces).lowercased()

        var names = trigger.split(separator: "+", omittingEmptySubsequences: false).map(String.init)

        // In `cmd++` the last `+` is the key itself, not a separator.
        if trigger == "+" || trigger.hasSuffix("++") {
            names = names.dropLast(2) + ["+"]
        }

        guard let keyName = names.popLast(), let key = Key(configName: keyName) else {
            return nil
        }

        var modifiers: Modifiers = []

        for name in names {
            guard let modifier = Modifiers(configName: name) else {
                return nil
            }

            modifiers.insert(modifier)
        }

        self.init(key, modifiers: modifiers)
    }
}
