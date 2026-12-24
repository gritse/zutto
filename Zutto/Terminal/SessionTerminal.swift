//
//  SessionTerminal.swift
//  Zutto
//

import SwiftTerm
import ZuttoProtocol

/// The terminal view of a session, as the session's shell has it (`SessionShell`):
/// SwiftTerm's view of the system an app runs on, with what it hands on. Each app has
/// its own, which is its own SwiftTerm delegate, and says that it is one of these.
///
/// Nothing here makes a view or decides when one shows a session: an app makes its
/// view when it has somewhere to show it, and hands it to the shell then
/// (`SessionShell.attach`), before the view was laid out: see `onResize`.
public protocol SessionTerminal: TerminalView {
    /// Receives what the view sends to the shell: what is typed and pasted, what the
    /// mouse does in a program that reads it, and the terminal's answers to questions
    /// that reached it.
    var onInput: (ArraySlice<UInt8>) -> Void { get set }

    /// Called when the terminal may have another size: other columns and rows, or cells
    /// of another size in pixels.
    ///
    /// The shell counts on it after a paint. A paint first gives the view the grid
    /// the session has, which is its last window's, and the session is told the
    /// view's own only when the view says here that it has one. So the view has to
    /// take its grid from its bounds after it read the paint: an app hands the shell
    /// a view that was not laid out yet, and puts it on screen once the shell says
    /// that it took over (`SessionShell.onAttach`). UIKit's view takes its grid from
    /// its bounds only when their size changes, and AppKit's when its frame is set,
    /// so a view that was laid out before would keep the other window's grid,
    /// whatever its own size, and say nothing.
    var onResize: () -> Void { get set }

    /// Called when the view was styled again, so its colors may be other ones.
    /// `windowColors` is the new one by then, as the shell reads it there and tells
    /// the session; a program that asked to be told of other colors is told by the
    /// view only after this, so that whatever it asks next is answered with them.
    var onRestyle: () -> Void { get set }

    /// Whether what is typed here goes nowhere now, as the session's connection is
    /// gone or may be. The shell says so, and drops what the view sends meanwhile: the
    /// view tells whoever types, in its app's way.
    var refusesTyping: Bool { get set }

    /// The colors the view was last styled with, as its terminal answers them, which
    /// the session is told. `nil` before the view was styled.
    var windowColors: WindowColors? { get }
}

// What the window knows and the session side has to be told: the tab's headless
// terminal answers programs from it.

extension SessionTerminal {
    /// The size the view's terminal has now, in cells and in the pixels of a cell.
    var terminalSize: TerminalSize {
        // SwiftTerm's view does not say how large its cells are, except as the terminal
        // delegate it also is, to a terminal that asks. It answers the same whichever
        // terminal asks (`MacTerminalView.swift` 4926 at `6d86d9f`, and the view for iOS
        // likewise), so one that only stands in for the asker will do.
        let cell = cellSizeInPixels(source: asker)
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
}

/// A terminal that stands in for whoever asks a view how large a cell is.
private let asker = Terminal(delegate: Nobody())

/// What the terminal that stands in has in place of a window. Nothing it sends is
/// wanted, and it is never given anything to read.
private nonisolated final class Nobody: TerminalDelegate {
    func send(source: Terminal, data: ArraySlice<UInt8>) {}
}
