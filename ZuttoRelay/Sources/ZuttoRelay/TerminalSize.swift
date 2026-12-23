//
//  TerminalSize.swift
//  Zutto
//

import Foundation

/// The size of a window's terminal: how many cells it has, and how large a cell is. The
/// shell's pty is told it, and so is the headless terminal, which answers from it when a
/// program asks for the size of the window or of a cell.
public nonisolated struct TerminalSize: Equatable, Sendable, Codable {
    public var cols: Int
    public var rows: Int

    /// The width of a cell in pixels, or zero while the window cannot tell.
    public var cellWidth: Int

    /// The height of a cell in pixels, or zero while the window cannot tell.
    public var cellHeight: Int

    /// A size of this many cells, each this many pixels large.
    public init(cols: Int, rows: Int, cellWidth: Int, cellHeight: Int) {
        self.cols = cols
        self.rows = rows
        self.cellWidth = cellWidth
        self.cellHeight = cellHeight
    }

    /// The names in a message, which a renamed property must not change.
    private enum CodingKeys: String, CodingKey {
        case cols, rows
        case cellWidth = "cell_width"
        case cellHeight = "cell_height"
    }

    /// The size as a pty takes it: cells, and the pixels they cover together. A pty
    /// counts each in 16 bits, and a number beyond that is told as the largest.
    package var winsize: winsize {
        .init(
            ws_row: UInt16(clamping: rows),
            ws_col: UInt16(clamping: cols),
            ws_xpixel: Self.pixels(of: cols, each: cellWidth),
            ws_ypixel: Self.pixels(of: rows, each: cellHeight)
        )
    }

    /// How many pixels a run of cells covers, as a pty can be told it. The two are
    /// multiplied so that numbers of any size give a number, and not a trap.
    private static func pixels(of cells: Int, each size: Int) -> UInt16 {
        guard cells > 0, size > 0 else {
            return 0
        }

        let (pixels, overflowed) = cells.multipliedReportingOverflow(by: size)

        return overflowed ? .max : UInt16(clamping: pixels)
    }
}
