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
    ///     grows its margins that reached its edges, and its tab stops from the last one
    ///     before its old edge, as SwiftTerm does (`Terminal.swift` 1457–1465 at
    ///     `31daa86`).
    ///   - cells: The screen's cells, to make a saved cursor wait to wrap; `nil` when they
    ///     are not in the paint.
    ///   - isCleared: Whether the screen is cleared once this is set, as the program's
    ///     screen that a program left with `?1049l` or `?1047l` is: a saved cursor that
    ///     waited to wrap is made to wait over a space then, and its margins, which the
    ///     clearing resets, are not set.
    ///   - isShown: Whether it is the screen that is shown, whose margins hold only
    ///     while their mode is set. A screen that is not shown keeps the margins it had
    ///     after the mode was reset on the other.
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
        isShown: Bool = false,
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

        if !isCleared, top != 0 || bottom != lastRow {
            text += "\u{1B}[\(top + 1);\(bottom + 1)r"
        }

        // Left and right margins hold only with their mode set: resetting it resets them.
        let left = min(max(screen.marginLeft, 0), lastColumn)
        let right = screen.marginRight == ownSize.cols - 1 ? lastColumn : min(max(screen.marginRight, left), lastColumn)

        if !isCleared, modes.isSet(RelayModes.marginMode) || !isShown, left != 0 || right != lastColumn {
            text += "\u{1B}[?\(RelayModes.marginMode)h\u{1B}[\(left + 1);\(right + 1)s"
        }

        let stops = Self.tabStops(screen.tabStops, grownFrom: ownSize.cols, to: size.cols)

        if stops != Array(stride(from: 0, to: size.cols, by: Self.tabStopWidth)) {
            text += "\u{1B}[3g" + stops.map { Self.cursorPosition(row: 0, column: $0) + "\u{1B}H" }.joined()
        }

        // Set at the bottom, as no push can, and pushed from there.
        if !screen.keyboardFlagStack.isEmpty || !screen.keyboardFlags.isEmpty {
            let flags = (screen.keyboardFlagStack + [screen.keyboardFlags]).map(\.rawValue)

            text += "\u{1B}[=\(flags[0]);1u" + flags.dropFirst().map { "\u{1B}[>\($0)u" }.joined()
        }

        return text
    }

    /// How far apart SwiftTerm puts the tab stops of a terminal that was just made. It
    /// does not read `TerminalOptions.tabStopWidth` (`Terminal.swift` 438 at `31daa86`),
    /// so a terminal says.
    static let tabStopWidth: Int = {
        let stops = Terminal(delegate: RelayScreenHost(), options: TerminalOptions.default).restorableState().normal.tabStops

        return stops.count > 1 ? stops[1] - stops[0] : 8
    }()

    /// The tab stops of a screen that gets wider or narrower, as SwiftTerm makes them:
    /// those that are still inside, and on a wider screen one every `tabStopWidth`
    /// columns from the last stop before the old edge.
    static func tabStops(_ stops: [Int], grownFrom ownColumns: Int, to columns: Int) -> [Int] {
        let inside = stops.filter { $0 < columns }

        guard columns > ownColumns else {
            return inside
        }

        let start = stops.last { $0 < ownColumns } ?? 0

        return Array(Set(inside).union(stride(from: start, to: columns, by: tabStopWidth))).sorted()
    }
}
