//
//  Config+Appearance.swift
//  Zutto
//

import AppKit
import IOKit.hidsystem
import SwiftTerm
import ZuttoRelay

// How the terminal looks and types: the settings whose values are AppKit and SwiftTerm
// types. They are kept apart from `Config.swift`, so the state and the reducers, which
// hold and read a `Config`, need neither framework.

nonisolated extension Config {
    // MARK: Font

    /// The font that comes with the app, in `Config/Fonts`. The app's `Info.plist` makes
    /// it available to the app alone, with `ATSApplicationFontsPath`.
    static let bundledFontFamily = "JetBrainsMono Nerd Font"

    /// The font the config names, or else the one that comes with the app. The system's
    /// monospaced font is the last resort, should neither be found.
    @MainActor
    var font: NSFont {
        let size = number("font-size") ?? NSFont.systemFontSize
        let families = fontFamilies + [Self.bundledFontFamily]

        for family in families {
            if let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) {
                return font
            }
        }

        return .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// The fonts `font-family` names, in order: the first one installed is used, as in
    /// Ghostty. An empty value starts the list anew.
    var fontFamilies: [String] {
        let families = strings("font-family")
        let start = families.lastIndex(of: "").map { $0 + 1 } ?? 0

        return Array(families[start...])
    }

    var fontThicken: Bool { bool("font-thicken") }

    // MARK: Drawing

    /// Whether the terminal draws with SwiftTerm's Metal renderer, which puts the glyphs in
    /// a texture and draws the cells on the GPU, instead of with Core Graphics. SwiftTerm
    /// calls it experimental, so it is off unless `metal-renderer = true`.
    var usesMetalRenderer: Bool { bool("metal-renderer") }

    // MARK: Colors

    var background: NSColor { color("background") ?? .textBackgroundColor }
    var foreground: NSColor { color("foreground") ?? .textColor }

    /// Whether the background the config or its theme gives is a dark one, or `nil` when
    /// neither gives one: it is the system's then, in the Mac's appearance. Zutto's window
    /// takes its appearance from it, whatever the title bar is like, as in Ghostty, so that
    /// the tabs, the notes and the buttons on that background can be read, and so do the
    /// system colors the config leaves (`drawingAppearance`).
    var isBackgroundDark: Bool? {
        string("background").flatMap(Self.parseColor).map { !WindowColor($0).isLight }
    }

    /// What a workspace paints behind its tab strip and, above it, behind the window's
    /// title bar: the terminal's background under a see-through title bar, and nothing
    /// under the system's own.
    var workspaceBackground: NSColor { titlebarStyle == .transparent ? background : .clear }

    // MARK: Splits

    /// The least opacity of a pane without the focus, Ghostty's.
    static let leastUnfocusedSplitOpacity: CGFloat = 0.15

    /// How opaque a pane without the focus is, 0.15 to 1, Ghostty's default 0.7: 1
    /// dims nothing.
    var unfocusedSplitOpacity: CGFloat {
        (number("unfocused-split-opacity") ?? 0.7).clamped(to: Self.leastUnfocusedSplitOpacity...1)
    }

    /// The colour a pane without the focus is dimmed with: the background by default.
    var unfocusedSplitFill: NSColor { color("unfocused-split-fill") ?? background }

    /// The line between two panes: as Ghostty's Mac app draws it by default, the
    /// background darkened, by a little on a light one and more on a dark one. A system
    /// background is taken in the appearance the line is drawn in, and not in the one of
    /// the moment, which the window may be about to change.
    var splitDividerColor: NSColor {
        color("split-divider-color") ?? NSColor(name: nil) { appearance in
            var line = background

            appearance.performAsCurrentDrawingAppearance {
                let isLight = WindowColor(Color(background)).isLight

                line = background.blended(withFraction: isLight ? 0.08 : 0.4, of: .black) ?? background
            }

            return line
        }
    }

    var cursorColor: NSColor? { color("cursor-color") }
    var cursorText: NSColor? { color("cursor-text") }
    var selectionBackground: NSColor? { color("selection-background") }
    var selectionForeground: NSColor? { color("selection-foreground") }

    /// What a terminal is drawn with, also where nothing gives the colour.
    var drawnCursorText: NSColor { cursorText ?? background }
    var drawnSelectionBackground: NSColor { selectionBackground ?? .selectedTextBackgroundColor }
    var drawnSelectionForeground: NSColor { selectionForeground ?? foreground }

    /// The colour a setting that takes one comes to. The cursor without one of its own is
    /// drawn in the text's.
    func drawnColor(of key: String) -> NSColor {
        switch key {
        case "background": background
        case "cursor-color": cursorColor ?? foreground
        case "cursor-text": drawnCursorText
        case "selection-background": drawnSelectionBackground
        case "selection-foreground": drawnSelectionForeground
        case "unfocused-split-fill": unfocusedSplitFill
        case "split-divider-color": splitDividerColor
        case "foreground": foreground
        default: preconditionFailure("Nothing is drawn with \(key)")
        }
    }

    /// One of the 16 ANSI colours.
    func paletteColor(_ index: Int) -> NSColor {
        Self.nsColor(palette[index])
    }

    /// The 16 ANSI colors: Zutto's defaults for a light or a dark background, as the
    /// background is (`WindowColor.isLight`), with each `palette = N=#rrggbb` applied, a
    /// theme's among them. The background may be a system color, so this is read in the
    /// drawing appearance it is for, as the view's colors and `WindowColors` are: an
    /// appearance switch changes the defaults with it.
    var palette: [Color] {
        var colors = DefaultPalette.colors(onLightBackground: WindowColor(Color(background)).isLight)

        for entry in strings("palette") {
            guard let entry = ConfigValueKind.paletteEntry(entry), let color = Self.parseColor(entry.color) else {
                continue
            }

            colors[entry.index] = color
        }

        return colors
    }

    // MARK: Padding

    /// The space between the terminal's text and the edge of its pane when the config
    /// gives none, in points.
    private static let defaultPadding: CGFloat = 10

    var paddingX: CGFloat { number("window-padding-x") ?? Self.defaultPadding }
    var paddingY: CGFloat { number("window-padding-y") ?? Self.defaultPadding }

    // MARK: Keyboard

    /// The Option keys that send Alt instead of typing special characters, as the
    /// device-specific bits of `NSEvent.modifierFlags`.
    var optionAsAltKeys: UInt {
        let left = UInt(NX_DEVICELALTKEYMASK)
        let right = UInt(NX_DEVICERALTKEYMASK)

        return switch string("macos-option-as-alt")?.lowercased() {
        case "left": left
        case "right": right
        case "false": 0
        default: left | right
        }
    }

    // MARK: Reading colors

    private func color(_ key: String) -> NSColor? {
        string(key).flatMap(Self.parseColor).map(Self.nsColor)
    }

    static func nsColor(_ color: Color) -> NSColor {
        NSColor(
            srgbRed: CGFloat(color.red) / 65535,
            green: CGFloat(color.green) / 65535,
            blue: CGFloat(color.blue) / 65535,
            alpha: 1
        )
    }

    /// Whether the two are one colour, however each is written. What is no colour is none.
    static func isSameColor(_ text: String?, _ other: String) -> Bool {
        guard let color = text.flatMap(parseColor), let other = parseColor(other) else {
            return false
        }

        return color == other
    }

    /// Reads a colour the way the config writes it (`ConfigColor`), with SwiftTerm.
    static func parseColor(_ text: String) -> Color? {
        guard let digits = ConfigColor.hexDigits(text) else {
            return nil
        }

        return Color.parse("#" + digits)
    }
}
