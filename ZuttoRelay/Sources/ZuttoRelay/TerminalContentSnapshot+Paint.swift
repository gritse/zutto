//
//  TerminalContentSnapshot+Paint.swift
//  Zutto
//

import SwiftTerm

// What a paint and a fingerprint read from a copy of a terminal's buffer.

nonisolated extension TerminalContentSnapshot {
    /// The same rows without the colors of the terminal, so that
    /// `ansiRepresentation()` writes the rows alone.
    package var withoutColors: TerminalContentSnapshot {
        TerminalContentSnapshot(
            inputState: inputState,
            bufferKind: bufferKind,
            dimensions: dimensions,
            capturedRange: capturedRange,
            liveTopRow: liveTopRow,
            rows: rows,
            cursorRow: cursorRow,
            cursorColumn: cursorColumn
        )
    }

    /// The row of the screen the cursor is in, counted from 0 at the top.
    var cursorScreenRow: Int {
        cursorRow - liveTopRow
    }

    /// The cells of a row of the screen, counted from 0 at the top, or none when that row
    /// was not copied.
    package func cells(onScreenRow row: Int) -> [TerminalCellSnapshot] {
        rows.first { $0.absoluteRow == liveTopRow + row }?.cells ?? []
    }
}
