//
//  RelayPainter+Wrap.swift
//  Hangar
//

import SwiftTerm

// The one thing about the cursor a paint has to guess: whether it waits to wrap.

nonisolated extension RelayPainter {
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
    func cursorWaitingToWrap(in snapshot: TerminalContentSnapshot, modes: RelayModes) -> String {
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

        // A wide character whose first half is in the last column does not fit: a
        // screen that does not reflow keeps one there after it got narrower, and
        // `ansiRepresentation()` writes it as a blank cell. Written again it would wrap.
        guard column + cells[column].width <= snapshot.dimensions.cols else {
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
