//
//  WindowColors.swift
//  Hangar
//

/// The colors a window's terminal is styled with, which the headless terminal of a tab
/// has to be told, so that it answers a program that asks for a color as the window
/// would. herdr-core calls these, with the size of a cell, the viewer's facts.
///
/// The cursor's color is not among them. SwiftTerm's view does not tell its own terminal
/// the color it draws the cursor in, so the window answers `OSC 12 ; ?` with the color a
/// program set, or else the foreground color. The headless terminal reads what programs
/// set too, and so gives the same answer without being told.
public nonisolated struct WindowColors: Equatable, Sendable, Codable {
    /// The color of text that has none of its own, which answers `OSC 10 ; ?`.
    var foreground: WindowColor

    /// The color behind text that has none of its own, which answers `OSC 11 ; ?`.
    var background: WindowColor

    /// The 16 ANSI colors, which the 256 that answer `OSC 4 ; N ; ?` are made of.
    var palette: [WindowColor]

    /// The colors of a window: its text and background, and the 16 ANSI colors.
    public init(foreground: WindowColor, background: WindowColor, palette: [WindowColor]) {
        self.foreground = foreground
        self.background = background
        self.palette = palette
    }

    /// The names in a message, which a renamed property must not change.
    private enum CodingKeys: String, CodingKey {
        case foreground, background, palette
    }
}
