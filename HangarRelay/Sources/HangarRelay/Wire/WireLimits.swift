//
//  WireLimits.swift
//  Hangar
//

/// The bounds of the numbers a peer of the session protocol may send, checked where a
/// message is read, before a number is used: a size becomes a terminal's buffers, and
/// what a count is multiplied with must not overflow. A number out of bounds makes the
/// message one that cannot be read (`WireError.malformedMessage`).
public nonisolated enum WireLimits {
    /// How many columns, and how many rows, a terminal may have. An 8K display
    /// filled with cells two pixels wide has 3840 columns, so no window comes near
    /// the bound. A terminal at the bound has 17 million cells, which SwiftTerm
    /// can still hold, where the billion a wrong number may ask for ends the process.
    static let cells = 1...4096

    /// How many pixels wide, and how many high, a cell may be. Zero while the window
    /// cannot tell.
    static let cellPixels = 0...4096

    /// How many colors a palette has: the 16 ANSI colors, no more and no fewer.
    /// SwiftTerm takes no other count, and says nothing when it leaves one out.
    static let paletteCount = 16

    /// A size that keeps to the bounds, for the side that sends one: a window whose
    /// own numbers are beyond them, as with a font of a size no one reads, would
    /// otherwise have its session refuse the size and end the connection, and the
    /// tab's shell with it.
    ///
    /// Columns and rows are brought within the bounds. A cell that is beyond them is
    /// told as not known, which zero means, and not as a size it does not have.
    public static func fitting(_ size: TerminalSize) -> TerminalSize {
        let hasCell = cellPixels.contains(size.cellWidth) && cellPixels.contains(size.cellHeight)

        return TerminalSize(
            cols: min(max(size.cols, cells.lowerBound), cells.upperBound),
            rows: min(max(size.rows, cells.lowerBound), cells.upperBound),
            cellWidth: hasCell ? size.cellWidth : 0,
            cellHeight: hasCell ? size.cellHeight : 0
        )
    }

    /// Checks the size of a window's terminal.
    static func check(_ size: TerminalSize) throws(WireError) {
        try check(cols: size.cols, rows: size.rows)

        guard cellPixels.contains(size.cellWidth), cellPixels.contains(size.cellHeight) else {
            throw .malformedMessage("a cell of \(size.cellWidth) by \(size.cellHeight) pixels is out of range")
        }
    }

    /// Checks a count of columns and rows, of a window's terminal or of a paint's step.
    static func check(cols: Int, rows: Int) throws(WireError) {
        guard cells.contains(cols), cells.contains(rows) else {
            throw .malformedMessage("a terminal of \(cols) by \(rows) cells is out of range")
        }
    }

    /// Checks the colors of a window's terminal.
    static func check(_ colors: WindowColors) throws(WireError) {
        guard colors.palette.count == paletteCount else {
            throw .malformedMessage("a palette of \(colors.palette.count) colors, and not \(paletteCount)")
        }
    }
}
