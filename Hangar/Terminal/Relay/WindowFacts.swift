//
//  WindowFacts.swift
//  Hangar
//

import SwiftTerm

/// What a window knows and the headless terminal of a tab has to be told, so that the
/// answers it gives to programs are the ones the window would give: the colors, and how
/// large a cell is. herdr-core calls these the viewer's facts.
///
/// The cursor's color is not among them. SwiftTerm's view does not tell its own terminal
/// the color it draws the cursor in, so the window answers `OSC 12 ; ?` with the color a
/// program set, or else the foreground color. The headless terminal reads what programs
/// set too, and so gives the same answer without being told.
nonisolated struct WindowFacts: Equatable, Sendable {
    /// The color of text that has none of its own, which answers `OSC 10 ; ?`.
    var foreground: Color

    /// The color behind text that has none of its own, which answers `OSC 11 ; ?`.
    var background: Color

    /// The 16 ANSI colors, which the 256 that answer `OSC 4 ; N ; ?` are made of.
    var palette: [Color]

    /// The width of a cell in pixels, or zero while the window cannot tell.
    var cellWidth: Int

    /// The height of a cell in pixels, or zero while the window cannot tell.
    var cellHeight: Int
}
