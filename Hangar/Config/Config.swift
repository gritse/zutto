//
//  Config.swift
//  Hangar
//

import AppKit
import IOKit.hidsystem
import SwiftTerm

/// The settings in Ghostty's `key = value` vocabulary, already read from wherever they
/// are stored: how the terminal looks, and which keys the commands are on. A setting
/// that was not given falls back to its default.
nonisolated struct Config: Equatable, Sendable {
    /// Every value given for a key, in order: `palette` and `keybind` repeat, other keys
    /// use the last one.
    private let values: [String: [String]]

    /// Which key each command is on: the defaults with every `keybind` line applied.
    let keybindings: Keybindings

    init(values: [String: [String]] = [:]) {
        self.values = values
        keybindings = Keybindings(lines: values["keybind"] ?? [])
    }

    // MARK: Settings

    @MainActor
    var font: NSFont {
        let size = number("font-size") ?? NSFont.systemFontSize

        if let family = string("font-family"),
           let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) {
            return font
        }

        return .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    var fontThicken: Bool { bool("font-thicken") }

    var background: NSColor { color("background") ?? .textBackgroundColor }
    var foreground: NSColor { color("foreground") ?? .textColor }

    var cursorColor: NSColor? { color("cursor-color") }
    var cursorText: NSColor? { color("cursor-text") }
    var selectionBackground: NSColor? { color("selection-background") }
    var selectionForeground: NSColor? { color("selection-foreground") }

    var paddingX: CGFloat { number("window-padding-x") ?? 0 }
    var paddingY: CGFloat { number("window-padding-y") ?? 0 }

    /// The 16 ANSI colors: SwiftTerm's defaults with each `palette = N=#rrggbb` applied.
    var palette: [Color] {
        var colors = Color.defaultInstalledColors

        for entry in values["palette"] ?? [] {
            let parts = entry.split(separator: "=", maxSplits: 1)

            guard parts.count == 2,
                  let index = Int(parts[0].trimmingCharacters(in: .whitespaces)),
                  colors.indices.contains(index),
                  let color = Self.parseColor(String(parts[1]))
            else {
                continue
            }

            colors[index] = color
        }

        return colors
    }

    /// The Option keys that send Alt instead of typing special characters, as the
    /// device-specific bits of `NSEvent.modifierFlags`.
    var optionAsAltKeys: UInt {
        let left = UInt(NX_DEVICELALTKEYMASK)
        let right = UInt(NX_DEVICERALTKEYMASK)

        return switch string("macos-option-as-alt") {
        case "left": left
        case "right": right
        case "false": 0
        default: left | right
        }
    }

    // MARK: Behaviour

    /// Whether the layout of workspaces and tabs is kept between launches. Off with
    /// `window-save-state = never`; Ghostty's other values, `always` and `default`, keep it.
    var savesWindowState: Bool { string("window-save-state")?.lowercased() != "never" }

    /// Whether a restored tab starts in the directory its last shell was in.
    var restoresTabDirectories: Bool { bool("tab-restore-working-directory") }

    /// Whether a new tab starts in the directory of the selected tab's shell.
    var newTabsInheritDirectory: Bool { bool("tab-inherit-working-directory") }

    /// Whether a tab without a name or a terminal title shows its position in the strip.
    /// With numbering off it shows the directory its shell is in.
    var numbersTabs: Bool { bool("tab-numbering") }

    // MARK: Values that could not be read

    /// The settings with a value this version does not understand, as `key = value`. Each
    /// of them keeps its default, and the loader names them in the log, so that a typo
    /// such as `tab-numbering = flase` does not pass unnoticed.
    var unreadableSettings: [String] {
        var unreadable: [String] = []

        for key in Self.switches {
            if let value = string(key), Self.bool(value) == nil {
                unreadable.append("\(key) = \(value)")
            }
        }

        if let value = string("window-save-state"), !Self.windowSaveStates.contains(value.lowercased()) {
            unreadable.append("window-save-state = \(value)")
        }

        return unreadable
    }

    /// The settings that are on or off. All of them are on unless turned off.
    private static let switches = [
        "font-thicken",
        "tab-restore-working-directory",
        "tab-inherit-working-directory",
        "tab-numbering",
    ]

    private static let windowSaveStates = ["always", "default", "never"]

    // MARK: Reading values

    private func string(_ key: String) -> String? {
        guard let value = values[key]?.last, !value.isEmpty else {
            return nil
        }

        return value
    }

    /// A setting that is on or off, and on when it is not given or cannot be read.
    private func bool(_ key: String) -> Bool {
        string(key).flatMap(Self.bool) ?? true
    }

    /// Reads `true` or `false`, in any letter case. Anything else is not a value.
    private static func bool(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    private func number(_ key: String) -> CGFloat? {
        guard let text = string(key), let number = Double(text) else {
            return nil
        }

        return CGFloat(number)
    }

    private func color(_ key: String) -> NSColor? {
        guard let text = string(key), let color = Self.parseColor(text) else {
            return nil
        }

        return NSColor(
            srgbRed: CGFloat(color.red) / 65535,
            green: CGFloat(color.green) / 65535,
            blue: CGFloat(color.blue) / 65535,
            alpha: 1
        )
    }

    /// Parses `#rrggbb`, with or without the `#`.
    private static func parseColor(_ text: String) -> Color? {
        let text = text.trimmingCharacters(in: .whitespaces)

        return Color.parse(text.hasPrefix("#") ? text : "#" + text)
    }
}
