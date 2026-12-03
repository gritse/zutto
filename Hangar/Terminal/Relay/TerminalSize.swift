//
//  TerminalSize.swift
//  Hangar
//

import Darwin

/// The size of a window's terminal: how many cells it has, and how large a cell is. The
/// shell's pty is told it, and so is the headless terminal, which answers from it when a
/// program asks for the size of the window or of a cell.
nonisolated struct TerminalSize: Equatable, Sendable, Codable {
    var cols: Int
    var rows: Int

    /// The width of a cell in pixels, or zero while the window cannot tell.
    var cellWidth: Int

    /// The height of a cell in pixels, or zero while the window cannot tell.
    var cellHeight: Int

    /// The names in a message, which a renamed property must not change.
    private enum CodingKeys: String, CodingKey {
        case cols, rows
        case cellWidth = "cell_width"
        case cellHeight = "cell_height"
    }

    /// The size as a pty takes it: cells, and the pixels they cover together.
    var winsize: winsize {
        Darwin.winsize(
            ws_row: UInt16(clamping: rows),
            ws_col: UInt16(clamping: cols),
            ws_xpixel: UInt16(clamping: cols * cellWidth),
            ws_ypixel: UInt16(clamping: rows * cellHeight)
        )
    }
}
