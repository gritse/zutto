//
//  RelayPainter+State.swift
//  Hangar
//

import SwiftTerm

// What a paint carries besides the rows: the colors, and what the terminal keeps about
// the screen that is shown: the saved cursor, the margins, the modes, and the cursor.

nonisolated extension RelayPainter {
    /// What is read from the buffer that is shown, with the terminal locked.
    private struct Shown {
        var x: Int
        var y: Int
        var scrollTop: Int
        var scrollBottom: Int
        var marginLeft: Int
        var marginRight: Int
        var savedX: Int
        var savedY: Int
        var savedPen: Attribute
        var pen: Attribute
        var cursorColor: Color?
    }

    private var shown: Shown {
        terminal.terminalLock.withLock {
            let buffer = terminal.buffer

            return Shown(
                x: buffer.x,
                y: buffer.y,
                scrollTop: buffer.scrollTop,
                scrollBottom: buffer.scrollBottom,
                marginLeft: buffer.marginLeft,
                marginRight: buffer.marginRight,
                savedX: buffer.savedX,
                savedY: buffer.savedY,
                savedPen: buffer.savedAttr,
                pen: terminal.currentAttribute,
                cursorColor: terminal.cursorColor
            )
        }
    }

    /// The colors as the terminal has them, with what a program set: the default
    /// foreground and background, the 256 of the palette, and the cursor's color if a
    /// program gave it one. `ansiRepresentation()` writes the first three the same way.
    func colors(of snapshot: TerminalContentSnapshot) -> String {
        var text = ""

        if let foreground = snapshot.foregroundColor {
            text += "\u{1B}]10;\(foreground.formatted())\u{07}"
        }

        if let background = snapshot.backgroundColor {
            text += "\u{1B}]11;\(background.formatted())\u{07}"
        }

        for (index, color) in snapshot.palette.enumerated() {
            text += "\u{1B}]4;\(index);\(color.formatted())\u{07}"
        }

        if let cursor = shown.cursorColor {
            text += "\u{1B}]12;\(cursor.formatted())\u{07}"
        }

        return text
    }

    /// What the terminal keeps about the screen that is shown, in an order in which no
    /// sequence undoes one before it: the saved cursor; the margins, which move the
    /// cursor; the cursor and the pen; and last the modes.
    ///
    /// The cursor is placed before the modes because with origin mode a place counts
    /// from the margins and cannot be outside them, where a cursor can be all the same.
    /// SwiftTerm leaves the cursor where it is when origin mode is set
    /// (`Terminal.swift` 7387–7389 at `6d86d9f`), so the place holds.
    ///
    /// - Parameters:
    ///   - modes: The terminal's modes.
    ///   - snapshot: The copy of the buffer that is shown.
    func state(modes: RelayModes, shown snapshot: TerminalContentSnapshot) -> String {
        let shown = shown
        let size = snapshot.dimensions
        var text = ""

        // A terminal that saved no cursor restores to the top left with a plain pen.
        if shown.savedX != 0 || shown.savedY != 0 || shown.savedPen.sgrParameters() != Attribute.empty.sgrParameters() {
            text += Self.cursorPosition(row: shown.savedY, column: shown.savedX) + shown.savedPen.sgrSequence + "\u{1B}7"
        }

        if shown.scrollTop != 0 || shown.scrollBottom != size.rows - 1 {
            text += "\u{1B}[\(shown.scrollTop + 1);\(shown.scrollBottom + 1)r"
        }

        if modes.isSet(RelayModes.marginMode) {
            text += "\u{1B}[?\(RelayModes.marginMode)h"

            if shown.marginLeft != 0 || shown.marginRight != size.cols - 1 {
                text += "\u{1B}[\(shown.marginLeft + 1);\(shown.marginRight + 1)s"
            }
        }

        text += Self.cursorPosition(row: shown.y, column: shown.x)
        text += cursorWaitingToWrap(in: snapshot, modes: modes)
        text += shown.pen.sgrSequence
        text += modes.sequences

        return text
    }

    /// Writes the last cell of the cursor's row again, when the cursor waits at the end
    /// of the row to wrap with the next character.
    ///
    /// SwiftTerm keeps that in a flag nothing outside can read (`Buffer.swift` 385 at
    /// `6d86d9f`): the cursor's column is the last one either way. So it is taken to
    /// wait when it stands in the last column on a cell that was written, which is where
    /// writing leaves it. Writing the cell again leaves a fresh terminal waiting too.
    ///
    /// The guess is wrong for a cursor that was moved onto a written cell in the last
    /// column and does not wait: `vim` on a line as wide as the window, for one. The
    /// fresh terminal then waits where the headless one does not, and the next
    /// character goes to the start of the next row in the one and replaces the last
    /// cell in the other, unless the program moves the cursor first, as a program that
    /// placed it there mostly does.
    ///
    /// A narrow cell that would not come out the same when it is written a second
    /// time is not written again, and its cursor does not wait in the fresh terminal.
    /// Those are the cells `ansiRepresentation()` places in a way of its own: one that
    /// a later scalar would make wide, such as a heart with `U+FE0F`, and a wide
    /// character made narrow with `U+FE0E`.
    private func cursorWaitingToWrap(in snapshot: TerminalContentSnapshot, modes: RelayModes) -> String {
        let cells = snapshot.cursorCells
        let last = snapshot.dimensions.cols - 1

        guard !modes.isSet(RelayModes.marginMode), snapshot.cursorColumn == last, cells.indices.contains(last) else {
            return ""
        }

        // The second half of a wide character has no text of its own.
        let column = cells[last].width == 0 ? last - 1 : last

        guard cells.indices.contains(column), !cells[column].isBlank else {
            return ""
        }

        guard cells[column].width > 1 || Self.isWrittenTheSameAgain(cells[column].text) else {
            return ""
        }

        return Self.cursorPosition(row: snapshot.cursorScreenRow, column: column)
            + cells[column].attribute.sgrSequence
            + cells[column].text
    }

    /// The two selectors that say whether a character is drawn as text or as an emoji,
    /// and with that how wide it is.
    private static let presentationSelectors: ClosedRange<UInt32> = 0xFE0E...0xFE0F

    /// Whether the text of a narrow cell makes the same narrow cell when a terminal
    /// reads it again: one scalar, or one with marks on it that take no room. SwiftTerm
    /// widens a cell for anything else that joins it (`Utilities.swift` 519–545 at
    /// `6d86d9f`).
    private static func isWrittenTheSameAgain(_ text: String) -> Bool {
        text.unicodeScalars.dropFirst().allSatisfy { scalar in
            scalar.properties.generalCategory == .nonspacingMark && !presentationSelectors.contains(scalar.value)
        }
    }
}
