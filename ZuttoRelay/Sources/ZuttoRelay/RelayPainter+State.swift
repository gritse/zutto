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

    /// What the terminal keeps about the screen that is shown and about itself, in an
    /// order in which no sequence undoes one before it: what the screen keeps of its own
    /// (`screen(_:modes:size:cells:)`); the cursor, and whether it waits to wrap; the
    /// character sets; the pen; and last the modes.
    ///
    /// The cursor is placed before the modes because with origin mode a place counts
    /// from the margins and cannot be outside them, where a cursor can be all the same.
    /// SwiftTerm leaves the cursor where it is when origin mode is set
    /// (`Terminal.swift` 7387–7389 at `6d86d9f`), so the place holds. The character sets
    /// come after the last cell that is written again, which they would change.
    ///
    /// - Parameters:
    ///   - state: What SwiftTerm keeps besides the cells, the colors and the modes.
    ///   - modes: The terminal's modes.
    ///   - snapshot: The copy of the buffer that is shown.
    func state(_ state: TerminalRestorableState, modes: RelayModes, shown snapshot: TerminalContentSnapshot) -> String {
        let shown = shown
        let screen = snapshot.inputState.isAlternateBuffer ? state.alternate : state.normal
        let sets = state.characterSets
        var text = self.screen(screen, modes: modes, size: snapshot.dimensions, ownSize: snapshot.dimensions, cells: snapshot)

        // The set in use differs from the one invoked only after `DECRC`, which brought
        // back the set `DECSC` saved; the saved cursor is in place by now, so `DECRC`
        // does it again, before the cursor and the modes it changes are set. Not when a
        // cell is written again after it, which the set would change.
        let invokedSet = sets.designations.indices.contains(sets.invoked) ? sets.designations[sets.invoked] : nil
        let restoresSet = sets.active != invokedSet
            && sets.active == screen.savedCursor.characterSet
            && !state.pendingWrap

        if restoresSet {
            text += Self.characterSets(sets.designations, invoked: sets.invoked)
            text += "\u{1B}8" + Self.undoingRestore(of: screen.savedCursor, modes: modes)
        }

        // Set again where the margins are as wide as the screen, which set nothing.
        if modes.isSet(RelayModes.marginMode) {
            text += "\u{1B}[?\(RelayModes.marginMode)h"
        }

        text += Self.cursorPosition(row: shown.y, column: shown.x)

        if state.pendingWrap {
            text += Self.cellWrittenAgain(row: shown.y, column: shown.x, of: screen, in: snapshot, modes: modes)
        }

        // Otherwise the invoked set is designated the set in use, which only a later
        // shift tells apart.
        if !restoresSet {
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

    /// What `DECRC` set that the paint sets otherwise: origin mode is reset, as the
    /// cursor is placed before the modes set it again, margin mode and protection come
    /// back as the modes have them. The place and the pen are set after.
    private static func undoingRestore(of saved: TerminalRestorableState.SavedCursor, modes: RelayModes) -> String {
        var text = ""

        if saved.originMode {
            text += "\u{1B}[?\(RelayModes.originMode)l"
        }

        if saved.marginMode, !modes.isSet(RelayModes.marginMode) {
            text += "\u{1B}[?\(RelayModes.marginMode)l"
        }

        if saved.characterProtection {
            text += "\u{1B}[0\"q"
        }

        return text
    }

    /// The sets designated to G0 to G3, and the shift that invokes one of them.
    static func characterSets(_ designations: [UInt8?], invoked: Int) -> String {
        let intermediates = ["(", ")", "*", "+"]
        var text = ""

        for (intermediate, designation) in zip(intermediates, designations) {
            if let designation {
                text += "\u{1B}" + intermediate + String(UnicodeScalar(designation))
            }
        }

        switch invoked {
        case 1: text += "\u{0E}"
        case 2: text += "\u{1B}n"
        case 3: text += "\u{1B}o"
        default: break
        }

        return text
    }
}
