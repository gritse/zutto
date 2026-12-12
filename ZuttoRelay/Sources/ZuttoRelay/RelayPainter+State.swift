//
//  RelayPainter+State.swift
//  Zutto
//

import SwiftTerm

// What a paint carries besides the rows: the colors, and what the terminal keeps about
// the screen that is shown and about itself: the cursor, the character sets, the pen
// and the modes.

nonisolated extension RelayPainter {
    /// What is read from the terminal about the cursor and the pen, with the terminal
    /// locked.
    private struct Shown {
        var x: Int
        var y: Int
        var pen: Attribute
        var cursorColor: Color?
    }

    private var shown: Shown {
        terminal.terminalLock.withLock {
            Shown(x: terminal.buffer.x, y: terminal.buffer.y, pen: terminal.currentAttribute, cursorColor: terminal.cursorColor)
        }
    }

    /// The colors as the terminal has them, with what a program set: the default
    /// foreground and background, the palette entries a program set, and the cursor's
    /// color if a program gave it one. The other entries follow from the default colors
    /// and the installed palette, in a fresh terminal as here, and go on following them:
    /// written, they would count as set by a program there, and stay when a program
    /// moves the default colors (SwiftTerm `isPaletteColorSetByProgram`).
    func colors(of snapshot: TerminalContentSnapshot) -> String {
        let setByProgram = terminal.terminalLock.withLock {
            snapshot.palette.indices.map { terminal.isPaletteColorSetByProgram(index: $0) }
        }
        var text = ""

        if let foreground = snapshot.foregroundColor {
            text += "\u{1B}]10;\(foreground.formatted())\u{07}"
        }

        if let background = snapshot.backgroundColor {
            text += "\u{1B}]11;\(background.formatted())\u{07}"
        }

        for (index, color) in snapshot.palette.enumerated() where setByProgram[index] {
            text += "\u{1B}]4;\(index);\(color.formatted())\u{07}"
        }

        if let cursor = shown.cursorColor {
            text += "\u{1B}]12;\(cursor.formatted())\u{07}"
        }

        return text
    }

    /// What the terminal keeps about the screen that is shown and about itself, in an
    /// order in which no sequence undoes one before it: what the screen keeps of its own
    /// (`screen(_:modes:size:cells:)`); the cursor, and whether it waits to wrap; the
    /// character sets; the pen; and last the modes.
    ///
    /// The cursor is placed before the modes because with origin mode a place counts
    /// from the margins and cannot be outside them, where a cursor can be all the same.
    /// SwiftTerm leaves the cursor where it is when origin mode is set
    /// (`Terminal.swift` 7388–7390 at `31daa86`), so the place holds. The character sets
    /// come after the last cell that is written again, which they would change.
    ///
    /// - Parameters:
    ///   - state: What SwiftTerm keeps besides the cells, the colors and the modes.
    ///   - modes: The terminal's modes.
    ///   - snapshot: The copy of the buffer that is shown.
    ///   - setsMarginMode: Whether the paint set the margin mode for a screen that is
    ///     not shown.
    func state(
        _ state: TerminalRestorableState,
        modes: RelayModes,
        shown snapshot: TerminalContentSnapshot,
        setsMarginMode: Bool
    ) -> String {
        let shown = shown
        let screen = snapshot.inputState.isAlternateBuffer ? state.alternate : state.normal
        let sets = state.characterSets

        // A screen not shown may have set the margin mode for its margins.
        var text = setsMarginMode && !modes.isSet(RelayModes.marginMode) ? "\u{1B}[?\(RelayModes.marginMode)l" : ""

        text += self.screen(screen, modes: modes, size: snapshot.dimensions, ownSize: snapshot.dimensions, cells: snapshot, isShown: true)

        let restore = Self.restoreAgain(screen, sets: sets, pendingWrap: state.pendingWrap, size: snapshot.dimensions, modes: modes)

        text += restore.text

        // Set again where the margins are as wide as the screen, which set nothing.
        if modes.isSet(RelayModes.marginMode) {
            text += "\u{1B}[?\(RelayModes.marginMode)h"
        }

        text += Self.cursorPosition(row: shown.y, column: shown.x)

        if state.pendingWrap {
            let margin = modes.isSet(RelayModes.marginMode) ? screen.marginRight : nil

            text += Self.cellWrittenAgain(row: shown.y, column: shown.x, in: snapshot, modes: modes, rightMargin: margin)
        }

        // Otherwise the invoked set is designated the set in use, which only a later
        // shift tells apart.
        if !restore.bringsSetBack {
            var designations = sets.designations

            if designations.indices.contains(sets.invoked) {
                designations[sets.invoked] = sets.active
            }

            text += Self.characterSets(designations, invoked: sets.invoked)
        }

        text += shown.pen.sgrSequence
        text += modes.sequences

        return text
    }
}
