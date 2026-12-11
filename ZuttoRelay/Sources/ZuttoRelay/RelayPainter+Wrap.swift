//
//  RelayPainter+Wrap.swift
//  Zutto
//

import SwiftTerm

// How a paint leaves a cursor waiting to wrap: by writing the cell it waits on again.

nonisolated extension RelayPainter {
    /// Writes the cell a cursor that waits to wrap stands on again, which leaves a fresh
    /// terminal's cursor waiting there too. SwiftTerm says whether it waits
    /// (`TerminalRestorableState.pendingWrap`, and the saved cursor's); a place alone
    /// cannot tell, as a cursor moved onto a written cell in the last column does not.
    ///
    /// A cursor waits in the last column, or on the right margin when the margins are
    /// set and it is not right of them, which the paint sets before it writes the cell. A narrow cell that would
    /// not come out the same when it is written a second time is not written again, and
    /// its cursor does not wait in the fresh terminal: those are the cells
    /// `ansiRepresentation()` places in a way of its own, one that a later scalar would
    /// make wide, such as a heart with `U+FE0F`, and a wide character made narrow with
    /// `U+FE0E`. With wrapping turned off a heart stays narrow, as the terminal wrote it
    /// then, so it is written with wrapping off, which the modes leave off after it.
    ///
    /// - Parameters:
    ///   - row: The cursor's row on the screen, from 0.
    ///   - column: The cursor's column, from 0.
    ///   - snapshot: The screen's cells.
    ///   - modes: The terminal's modes.
    ///   - rightMargin: The right margin the terminal that reads it has then, or `nil`
    ///     when it has none.
    static func cellWrittenAgain(
        row: Int,
        column: Int,
        in snapshot: TerminalContentSnapshot,
        modes: RelayModes,
        rightMargin: Int?
    ) -> String {
        let cells = snapshot.cells(onScreenRow: row)
        let last = snapshot.dimensions.cols - 1
        let edge = rightMargin.map { column <= $0 ? min($0, last) : last } ?? last

        guard column == edge, cells.indices.contains(column) else {
            return ""
        }

        // The second half of a wide character has no text of its own.
        let start = cells[column].width == 0 ? column - 1 : column

        guard cells.indices.contains(start), !cells[start].isBlank else {
            return ""
        }

        // A wide character whose first half is in the last column does not fit: a
        // screen that does not reflow keeps one there after it got narrower, and
        // `ansiRepresentation()` writes it as a blank cell. Written again it would wrap.
        guard start + cells[start].width <= edge + 1 else {
            return ""
        }

        var text = ""

        if !wraps(modes) {
            text += "\u{1B}[?\(RelayModes.wraparoundMode)l"
        } else if cells[start].width == 1 && !isWrittenTheSameAgain(cells[start].text) {
            return ""
        }

        return text + cursorPosition(row: row, column: start) + cells[start].attribute.sgrSequence + cells[start].text
    }

    /// Whether the terminal wraps at the end of a row. A cell is written again with
    /// wrapping off when it does not, as the terminal wrote it then.
    static func wraps(_ modes: RelayModes) -> Bool {
        modes.privateModes[RelayModes.wraparoundMode] ?? true
    }

    /// The two selectors that say whether a character is drawn as text or as an emoji,
    /// and with that how wide it is.
    private static let presentationSelectors: ClosedRange<UInt32> = 0xFE0E...0xFE0F

    /// Whether the text of a narrow cell makes the same narrow cell when a terminal
    /// reads it again: one scalar, or one with marks on it that take no room. SwiftTerm
    /// widens a cell for anything else that joins it (`Utilities.swift` 519–545 at
    /// `31daa86`).
    private static func isWrittenTheSameAgain(_ text: String) -> Bool {
        text.unicodeScalars.dropFirst().allSatisfy { scalar in
            scalar.properties.generalCategory == .nonspacingMark && !presentationSelectors.contains(scalar.value)
        }
    }
}
