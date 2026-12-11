//
//  RelayedTerminalView+Window.swift
//  Zutto
//

import AppKit
import SwiftTerm
import ZuttoRelay

// What the window knows and the session side has to be told: the tab's headless
// terminal answers programs from it.

extension RelayedTerminalView {
    /// The colors the view is styled with. `nil` before the view has a config.
    var windowColors: WindowColors? {
        guard let config else {
            return nil
        }

        var colors: WindowColors?

        // The system colors a config falls back to take the value they have in the
        // view's appearance, as they do when the view is styled.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            colors = WindowColors(
                foreground: WindowColor(Color(config.foreground)),
                background: WindowColor(Color(config.background)),
                palette: config.palette.map { WindowColor($0) },
                cursor: config.cursorColor.map { WindowColor(Color($0)) }
            )
        }

        return colors
    }

    /// The size the view's terminal has now, in cells and in the pixels of a cell.
    var terminalSize: TerminalSize {
        // SwiftTerm's view does not say how large its cells are, except as the terminal
        // delegate it also is, to a terminal that asks. It answers the same whichever
        // terminal asks (`MacTerminalView.swift` 4926 at `6d86d9f`), so one that only
        // stands in for the asker will do.
        let cell = cellSizeInPixels(source: Self.asker)
        let cells = terminalDimensions

        let size = TerminalSize(
            cols: cells.cols,
            rows: cells.rows,
            cellWidth: cell?.width ?? 0,
            cellHeight: cell?.height ?? 0
        )

        // The session refuses a size beyond what a terminal may have, and ends the
        // connection over it. So the window tells none, whatever its font is.
        return WireLimits.fitting(size)
    }

    /// What the view's terminal looks like, to compare with the headless terminal it
    /// was painted from. `nil` when the view has no terminal to copy.
    var fingerprint: ScreenFingerprint? {
        guard let normal = terminalContentSnapshot(region: .all, buffer: .normal) else {
            return nil
        }

        let alternate = normal.inputState.isAlternateBuffer ? terminalContentSnapshot(region: .all, buffer: .alt) : nil

        return ScreenFingerprint(normal: normal, alternate: alternate)
    }

    /// A terminal that stands in for whoever asks the view how large a cell is.
    private static let asker = Terminal(delegate: Nobody())

    /// What the terminal that stands in has in place of a window. Nothing it sends is
    /// wanted, and it is never given anything to read.
    private nonisolated final class Nobody: TerminalDelegate {
        func send(source: Terminal, data: ArraySlice<UInt8>) {}
    }
}
