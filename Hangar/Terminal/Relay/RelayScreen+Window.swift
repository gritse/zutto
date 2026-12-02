//
//  RelayScreen+Window.swift
//  Hangar
//

import SwiftTerm

// What the window tells the headless terminal: its size and its colors, and when a
// terminal of the window's starts or stops showing the tab.

nonisolated extension RelayScreen {
    /// Takes the size the window's terminal has now.
    func resize(to size: TerminalSize) {
        let hasCellSize = size.cellWidth > 0 && size.cellHeight > 0

        host.cellSize = hasCellSize ? (size.cellWidth, size.cellHeight) : nil

        terminal.terminalLock.withLock {
            terminal.resize(cols: size.cols, rows: size.rows)

            if hasCellSize {
                terminal.updatePixelGeometry(cellWidth: size.cellWidth, cellHeight: size.cellHeight)
            }
        }

        // A program that asked for size reports gets the window's.
        _ = host.takeSent()
    }

    /// Takes the colors the window's terminal was styled with, as that terminal does:
    /// in place of whatever a program had set.
    func restyle(_ colors: WindowColors) {
        terminal.terminalLock.withLock {
            terminal.installPalette(colors: colors.palette)
            terminal.backgroundColor = colors.background
            terminal.foregroundColor = colors.foreground
        }

        _ = host.takeSent()
    }

    /// A window's terminal shows the tab from here on.
    ///
    /// - Returns: The paint that brings that terminal to where this one is.
    func attach() -> RelayPaint {
        hasWindow = true

        // The window's terminal says so when it has the keyboard, and when it loses it.
        setFocus(true)

        return paint()
    }

    /// The tab has no window's terminal from here on.
    func detach() {
        hasWindow = false

        // A program that asks is told that nobody is looking. The window's terminal
        // has said so itself if the program was listening already.
        setFocus(false)
    }

    /// Whether the terminal counts as having the keyboard, which it tells a program
    /// that turns focus reports on. The report it sends for the change is dropped.
    private func setFocus(_ isFocused: Bool) {
        terminal.terminalLock.withLock {
            terminal.setTerminalFocus(isFocused)
        }

        _ = host.takeSent()
    }

    /// Builds the paint that brings a fresh terminal to where this one is, between what
    /// was read so far and what is read next.
    ///
    /// The terminal is first brought out of any sequence it is in, and made to drop half
    /// a character it holds, because the paint starts a fresh terminal between sequences
    /// and the two then read the same bytes. So a sequence the shell was in the middle
    /// of printing, an image or a long clipboard command, is cut short in both, and so
    /// is a character whose bytes two reads share. A sequence the splitter still keeps
    /// back is not: neither terminal has read any of it. herdr-core hands a viewer the
    /// half sequence to go on from (`viewers.rs` at `d214843`), which SwiftTerm does not
    /// let be read.
    func paint() -> RelayPaint {
        let painter = RelayPainter(terminal: terminal, host: host) { [self] bytes in
            ask(bytes)
        }

        let paint = painter.paint()

        splitter.terminalIsBetweenSequences()

        return paint
    }
}
