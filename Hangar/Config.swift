//
//  Config.swift
//  Hangar
//

import AppKit
import IOKit.hidsystem
import SwiftTerm

/// Settings from `~/.config/hangar/config`, in Ghostty's `key = value` format.
///
/// A `theme` setting names a file in `~/.config/hangar/themes` written in the same
/// format; the config file overrides what the theme sets.
struct Config: Equatable {
    static let directory = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/hangar")

    /// Every value given for a key, in file order: `palette` repeats, other keys use the last one.
    private let values: [String: [String]]

    init(dark: Bool) {
        let main = Self.read(Self.directory.appending(path: "config"))

        var themed: [String: [String]] = [:]

        if let theme = main["theme"]?.last {
            let name = Self.themeName(theme, dark: dark)

            themed = Self.read(Self.directory.appending(path: "themes").appending(path: name))
        }

        values = themed.merging(main) { $0 + $1 }
    }

    // MARK: Settings

    var font: NSFont {
        let size = number("font-size") ?? NSFont.systemFontSize

        if let family = string("font-family"),
           let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) {
            return font
        }

        return .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    var fontThicken: Bool { string("font-thicken") != "false" }

    var background: NSColor { color("background") ?? .textBackgroundColor }
    var foreground: NSColor { color("foreground") ?? .textColor }
    var backgroundOpacity: CGFloat { number("background-opacity") ?? 1 }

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

    // MARK: Parsing

    private func string(_ key: String) -> String? {
        guard let value = values[key]?.last, !value.isEmpty else {
            return nil
        }

        return value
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

    /// Picks the name for the current appearance out of `light:Name,dark:Other`; a plain name is used as is.
    private static func themeName(_ value: String, dark: Bool) -> String {
        let prefix = dark ? "dark:" : "light:"

        for part in value.split(separator: ",") {
            let name = part.trimmingCharacters(in: .whitespaces)

            if name.hasPrefix(prefix) {
                return String(name.dropFirst(prefix.count))
            }
        }

        return value
    }

    /// Reads `key = value` lines, skipping blank lines and `#` comments. A missing file reads as empty.
    private static func read(_ file: URL) -> [String: [String]] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return [:]
        }

        var values: [String: [String]] = [:]

        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)

            guard !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else {
                continue
            }

            let key = line[..<separator].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)

            values[key, default: []].append(value)
        }

        return values
    }
}
