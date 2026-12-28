//
//  TerminalStyle.swift
//  ZuttoTerminal
//

#if os(iOS)

public import SwiftUI

/// How a terminal looks: its font and its colours, for the light and for the dark appearance, which it follows by
/// itself. Programs that ask for the colours are told them.
public nonisolated struct TerminalStyle: Equatable, Sendable {
    /// A font in the app's bundle, by its name; `nil`: the system's monospaced.
    public var fontName: String?

    public var fontSize: CGFloat

    public var light: Palette
    public var dark: Palette

    /// The system's monospaced font, and colours that read on white and on near black: GitHub's terminal colours,
    /// as the Mac app's.
    public static let standard = TerminalStyle(
        fontName: nil,
        fontSize: 13,
        light: Palette(
            text: Color(hex: 0x24292F),
            background: Color(hex: 0xFFFFFF),
            cursor: Color(hex: 0x24292F),
            selection: Color(hex: 0xB6D7FF),
            ansi: [
                0x24292F, 0xCF222E, 0x116329, 0x9A6700, 0x0969DA, 0x8250DF, 0x1B7C83, 0x6E7781,
                0x57606A, 0xA40E26, 0x1A7F37, 0x633C01, 0x218BFF, 0xA475F9, 0x3192AA, 0x8C959F,
            ].map(Color.init(hex:))
        ),
        dark: Palette(
            text: Color(hex: 0xE6EDF3),
            background: Color(hex: 0x0D1117),
            cursor: Color(hex: 0xE6EDF3),
            selection: Color(hex: 0x264F78),
            ansi: [
                0x484F58, 0xFF7B72, 0x3FB950, 0xD29922, 0x58A6FF, 0xBC8CFF, 0x39C5CF, 0xB1BAC4,
                0x6E7681, 0xFFA198, 0x56D364, 0xE3B341, 0x79C0FF, 0xD2A8FF, 0x56D4DD, 0xFFFFFF,
            ].map(Color.init(hex:))
        )
    )

    /// The same with text of another size, as `ZuttoStore.terminalTextSize` has it.
    public func sized(_ size: Int) -> TerminalStyle {
        var style = self

        style.fontSize = CGFloat(size)

        return style
    }

    public init(fontName: String?, fontSize: CGFloat, light: Palette, dark: Palette) {
        self.fontName = fontName
        self.fontSize = fontSize
        self.light = light
        self.dark = dark
    }

    /// The colours of one appearance.
    public struct Palette: Equatable, Sendable {
        public var text: Color

        /// Also for the padding around the terminal, inside the surface.
        public var background: Color

        public var cursor: Color
        public var selection: Color

        /// The sixteen colours a program names by number. With another count than sixteen, the terminal keeps its
        /// own.
        public var ansi: [Color]

        public init(text: Color, background: Color, cursor: Color, selection: Color, ansi: [Color]) {
            self.text = text
            self.background = background
            self.cursor = cursor
            self.selection = selection
            self.ansi = ansi
        }
    }
}

nonisolated extension Color {
    /// A colour from its red, green and blue, eight bits each.
    fileprivate init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

#endif
