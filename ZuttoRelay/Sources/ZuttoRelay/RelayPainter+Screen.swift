//
//  RelayPainter+Screen.swift
//  Zutto
//

import SwiftTerm

// What a paint carries of what each screen keeps of its own: the saved cursor, the
// margins, the tab stops and the kitty keyboard flags.

nonisolated extension RelayPainter {
    /// What a screen keeps of its own, for the screen that is active in the terminal that
    /// reads it: the saved cursor; the margins, which the saved cursor's margin mode
    /// would reset; the tab stops; and the kitty keyboard flags, pushed as a program
    /// pushes them. What is as in a terminal that was just made gets nothing.
    ///
    /// - Parameters:
    ///   - screen: What the screen keeps.
    ///   - modes: The terminal's modes.
    ///   - size: The size of the terminal that reads it, which places and margins are
    ///     kept inside.
    ///   - ownSize: The size the screen has in the headless terminal: the screen behind
    ///     a full-screen program keeps the one it had until the program leaves, and then
    ///     its margins and tab stops grow with it when they reached its edges.
    ///   - cells: The screen's cells, to make a saved cursor wait to wrap; `nil` when they
    ///     are not in the paint.
    ///   - isCleared: Whether the screen is cleared once this is set, as the program's
    ///     screen is when it is set while not shown: a saved cursor that waited to wrap
    ///     is made to wait over a space then.
    ///   - isAtSavedPlace: Whether the cursor is at the saved place already, put there
    ///     before a resize, which moved it as the rows reflowed, as the headless terminal
    ///     moves the saved cursor when the screen gets its size.
    func screen(
        _ screen: TerminalRestorableState.Screen,
        modes: RelayModes,
        size: TerminalDimensions,
        ownSize: TerminalDimensions,
        cells: TerminalContentSnapshot?,
        isCleared: Bool = false,
        isAtSavedPlace: Bool = false
    ) -> String {
        let lastRow = size.rows - 1
        let lastColumn = size.cols - 1
        let sameSize = size == ownSize
        var text = Self.savedCursor(
            screen,
            size: size,
            cells: sameSize ? cells : nil,
            modes: modes,
            isCleared: isCleared,
            isAtSavedPlace: isAtSavedPlace
        )

        let top = min(max(screen.scrollTop, 0), lastRow)
        let bottom = screen.scrollBottom == ownSize.rows - 1 ? lastRow : min(max(screen.scrollBottom, top), lastRow)

        if top != 0 || bottom != lastRow {
            text += "\u{1B}[\(top + 1);\(bottom + 1)r"
        }

        // Left and right margins hold only with their mode set: resetting it resets them.
        let left = min(max(screen.marginLeft, 0), lastColumn)
        let right = screen.marginRight == ownSize.cols - 1 ? lastColumn : min(max(screen.marginRight, left), lastColumn)

        if modes.isSet(RelayModes.marginMode), left != 0 || right != lastColumn {
            text += "\u{1B}[?\(RelayModes.marginMode)h\u{1B}[\(left + 1);\(right + 1)s"
        }

        let stops = screen.tabStops.filter { $0 <= lastColumn }

        if screen.tabStops != Array(stride(from: 0, to: ownSize.cols, by: 8)) {
            text += "\u{1B}[3g" + stops.map { Self.cursorPosition(row: 0, column: $0) + "\u{1B}H" }.joined()
        }

        // Set at the bottom, as no push can, and pushed from there.
        if !screen.keyboardFlagStack.isEmpty || !screen.keyboardFlags.isEmpty {
            let flags = (screen.keyboardFlagStack + [screen.keyboardFlags]).map(\.rawValue)

            text += "\u{1B}[=\(flags[0]);1u" + flags.dropFirst().map { "\u{1B}[>\($0)u" }.joined()
        }

        return text
    }

    /// What `DECSC` saved on a screen, saved again: the place, waiting to wrap if it did,
    /// the pen, the character set, origin mode, margin mode and protection, each set
    /// for the save and taken back after it. Nothing for a screen that saved nothing,
    /// whose restore goes to the top left with a plain pen.
    private static func savedCursor(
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

        if saved.marginMode {
            set += "\u{1B}[?\(RelayModes.marginMode)h"
            reset += "\u{1B}[?\(RelayModes.marginMode)l"
        }

        if saved.characterProtection {
            set += "\u{1B}[1\"q"
            reset += "\u{1B}[0\"q"
        }

        let row = min(saved.y, size.rows - 1)
        let column = min(saved.x, size.cols - 1)
        var text = isAtSavedPlace ? "" : cursorPosition(row: row, column: column)

        // A cell that was erased after the save is written as a space, and erased again
        // once the cursor is saved.
        var erase = ""

        if saved.pendingWrap, let cells {
            let again = cellWrittenAgain(row: row, column: column, of: screen, in: cells, modes: modes)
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
