//
//  RelayPainter+Restore.swift
//  Zutto
//

import SwiftTerm

// What only a `DECRC` sets, and how a paint has the terminal that reads it do one.

nonisolated extension RelayPainter {
    /// A `DECRC` of the shown screen's saved cursor, which is in place by then, for what
    /// nothing else sets, before the cursor, the pen and the modes, which it changes
    /// too, are set:
    ///
    /// - The set in use, when it differs from the one invoked: only `DECRC` brings back
    ///   a set without designating it, the one `DECSC` saved. Not when a cell is written
    ///   again after it, which the set would change.
    /// - Left and right margins while their mode is reset, which resetting the mode
    ///   would reset too: they are set with the mode, and `DECRC` of a cursor saved
    ///   without it takes it back. The invoked set is designated again after it, as
    ///   `DECRC` brought back the saved one.
    ///
    /// - Returns: The sequences, and whether they brought back the set in use.
    static func restoreAgain(
        _ screen: TerminalRestorableState.Screen,
        sets: TerminalRestorableState.CharacterSets,
        pendingWrap: Bool,
        size: TerminalDimensions,
        modes: RelayModes
    ) -> (text: String, bringsSetBack: Bool) {
        let saved = screen.savedCursor
        let invokedSet = sets.designations.indices.contains(sets.invoked) ? sets.designations[sets.invoked] : nil
        let bringsSetBack = sets.active != invokedSet && sets.active == saved.characterSet && !pendingWrap
        let left = min(max(screen.marginLeft, 0), size.cols - 1)
        let right = min(max(screen.marginRight, left), size.cols - 1)
        let keepsMargins = !modes.isSet(RelayModes.marginMode) && !saved.marginMode && (left != 0 || right != size.cols - 1)

        guard bringsSetBack || keepsMargins else {
            return ("", false)
        }

        var text = ""

        if keepsMargins {
            text += "\u{1B}[?\(RelayModes.marginMode)h\u{1B}[\(left + 1);\(right + 1)s"
        }

        if bringsSetBack {
            text += characterSets(sets.designations, invoked: sets.invoked)
        }

        text += "\u{1B}8" + undoingRestore(of: saved, modes: modes)

        if !bringsSetBack {
            let intermediates = ["(", ")", "*", "+"]

            if intermediates.indices.contains(sets.invoked) {
                text += "\u{1B}" + intermediates[sets.invoked] + String(UnicodeScalar(sets.active ?? UInt8(ascii: "B")))
            }
        }

        return (text, bringsSetBack)
    }

    /// What `DECRC` set that the paint sets otherwise: origin mode is reset, as the
    /// cursor is placed before the modes set it again, margin mode and protection come
    /// back as the modes have them. The place and the pen are set after.
    static func undoingRestore(of saved: TerminalRestorableState.SavedCursor, modes: RelayModes) -> String {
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
}
