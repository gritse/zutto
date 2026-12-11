//
//  RelayPainter+SavedCursor.swift
//  Zutto
//

import SwiftTerm

// What a paint carries of the cursor a program saved on a screen with `DECSC`.

nonisolated extension RelayPainter {
    /// What `DECSC` saved on a screen, saved again: the place, waiting to wrap if it did,
    /// the pen, the character set, origin mode, margin mode and protection, each set
    /// for the save and taken back after it. Nothing for a screen that saved nothing,
    /// whose restore goes to the top left with a plain pen.
    static func savedCursor(
        _ screen: TerminalRestorableState.Screen,
        size: TerminalDimensions,
        cells: TerminalContentSnapshot?,
        modes: RelayModes,
        isCleared: Bool,
        isAtSavedPlace: Bool
    ) -> String {
        let saved = screen.savedCursor

        guard saved.x != 0 || saved.y != 0 || saved.pendingWrap
            || saved.attribute.sgrParameters() != Attribute.empty.sgrParameters() || saved.characterSet != nil
            || saved.originMode || saved.marginMode || saved.characterProtection
        else {
            return ""
        }

        var set = ""
        var reset = ""

        if let characterSet = saved.characterSet {
            set += "\u{1B}(" + String(UnicodeScalar(characterSet))
            reset += "\u{1B}(B"
        }

        if saved.originMode {
            set += "\u{1B}[?6h"
            reset += "\u{1B}[?6l"
        }

        // Set either way, as an earlier part of the paint may have set the mode.
        set += "\u{1B}[?\(RelayModes.marginMode)\(saved.marginMode ? "h" : "l")"

        if saved.marginMode {
            reset += "\u{1B}[?\(RelayModes.marginMode)l"
        }

        if saved.characterProtection {
            set += "\u{1B}[1\"q"
            reset += "\u{1B}[0\"q"
        }

        let row = min(saved.y, size.rows - 1)
        let column = min(saved.x, size.cols - 1)
        var text = ""

        // A cursor that waited on the right margin waits there again only with the
        // margins set, which a margin mode the save did not have resets before it.
        let left = min(max(screen.marginLeft, 0), column)
        let waitsOnTheMargin = saved.pendingWrap && cells != nil && column == screen.marginRight && column < size.cols - 1

        if waitsOnTheMargin {
            text += "\u{1B}[?\(RelayModes.marginMode)h\u{1B}[\(left + 1);\(column + 1)s"
        }

        text += isAtSavedPlace ? "" : cursorPosition(row: row, column: column)

        // A cell that was erased after the save is written as a space, and erased again
        // once the cursor is saved.
        var erase = ""

        if saved.pendingWrap, let cells {
            let margin = waitsOnTheMargin ? column : nil
            let again = cellWrittenAgain(row: row, column: column, in: cells, modes: modes, rightMargin: margin)

            if !again.isEmpty, !wraps(modes) {
                reset += "\u{1B}[?\(RelayModes.wraparoundMode)h"
            }
            let cell = cells.cells(onScreenRow: row).indices.contains(column) ? cells.cells(onScreenRow: row)[column] : nil

            if again.isEmpty, let cell, cell.isBlank, cell.width == 1, column == size.cols - 1 {
                text += " "
                erase = cursorPosition(row: row, column: column) + cell.attribute.sgrSequence + "\u{1B}[X"
            } else {
                text += again
            }
        } else if saved.pendingWrap, isCleared, column == size.cols - 1 {
            text += " "
        }

        return text + saved.attribute.sgrSequence + set + "\u{1B}7" + reset + erase + "\u{1B}[0m"
    }
}
