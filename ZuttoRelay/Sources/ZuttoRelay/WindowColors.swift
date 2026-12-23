//
//  WindowColors.swift
//  Zutto
//

/// The colors a window's terminal is styled with, which the headless terminal of a tab
/// has to be told, so that it answers a program that asks for a color as the window
/// would. herdr-core calls these, with the size of a cell, the viewer's facts.
///
/// Whether the terminal is light or dark, which `CSI ? 996 n` asks, is not told: it is
/// the background's (`WindowColor.isLight`), so both terminals judge it the same, also
/// with a window from before it was answered.
public nonisolated struct WindowColors: Equatable, Sendable, Codable {
    /// The color of text that has none of its own, which answers `OSC 10 ; ?`.
    package var foreground: WindowColor

    /// The color behind text that has none of its own, which answers `OSC 11 ; ?`.
    package var background: WindowColor

    /// The 16 ANSI colors, which the 256 that answer `OSC 4 ; N ; ?` are made of.
    package var palette: [WindowColor]

    /// The color the cursor is drawn in while no program set one, which answers
    /// `OSC 12 ; ?` then. `nil` when the window draws it in the foreground color, which
    /// is then the answer. A window from before it was told leaves it out, and a
    /// session from before it was told does not read it: both answer with the
    /// foreground, as they did.
    package var cursor: WindowColor?

    /// The colors of a window: its text and background, the 16 ANSI colors, and the
    /// cursor's when it has one of its own.
    public init(foreground: WindowColor, background: WindowColor, palette: [WindowColor], cursor: WindowColor? = nil) {
        self.foreground = foreground
        self.background = background
        self.palette = palette
        self.cursor = cursor
    }

    /// Whether a session takes them, as the window's: one that is told colors that do
    /// not fit what a message may hold (`WireLimits`) ends the connection that told
    /// them. Colors from elsewhere, as a Zutto tells its agent, are handed on only so.
    public var fitTheWire: Bool {
        (try? WireLimits.check(self)) != nil
    }

    /// The names in a message, which a renamed property must not change.
    private enum CodingKeys: String, CodingKey {
        case foreground, background, palette, cursor
    }
}
