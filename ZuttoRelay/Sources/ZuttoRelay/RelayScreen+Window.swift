//
//  RelayScreen+Window.swift
//  Zutto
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
    /// in place of whatever a program had set. A cursor color a program set is the
    /// exception: it stays, drawn and answered, until the program gives it back, as in
    /// the window's terminal. Light or dark is the new background's from here on.
    ///
    /// A program that asked to be told of new colors (`CSI ? 2031 h`) is told by the
    /// window's terminal, which has the same colors and the same request. This one
    /// tells it only while no window's terminal shows the tab, as when a window that
    /// connects to the session restyles it before it attaches.
    ///
    /// - Parameter ifChanged: Whether they are taken only when they are other ones
    ///   than the last. A window that connects to a session that ran without it asks
    ///   so: with the same colors again, what a program set meanwhile stays.
    /// - Returns: What goes to the shell: the news of other colors, when nobody else
    ///   tells it.
    @discardableResult
    func restyle(_ colors: WindowColors, ifChanged: Bool = false) -> [UInt8] {
        guard !ifChanged || colors != styledWith else {
            return []
        }

        let isNew = colors != styledWith
        let scheme: TerminalColorScheme = colors.background.isLight ? .light : .dark

        styledWith = colors

        terminal.terminalLock.withLock {
            terminal.installPalette(colors: colors.palette.map(\.terminalColor))
            terminal.backgroundColor = colors.background.terminalColor
            terminal.foregroundColor = colors.foreground.terminalColor
            terminal.defaultCursorColor = colors.cursor?.terminalColor

            // Told whenever a color changed, not only light or dark: a program such as
            // Neovim asks for the colors again when it is told.
            terminal.updateColorScheme(scheme, notify: isNew)
        }

        let sent = host.takeSent()

        return hasWindow ? [] : sent
    }

    /// The tab has no window's terminal from here on.
    ///
    /// - Returns: What goes to the shell: the report that the focus is gone, for a
    ///   program that turned focus reports on. The window's terminal does not send
    ///   it: SwiftTerm's view says nothing once it was closed
    ///   (`MacTerminalView.swift` 1028–1029 at `6d86d9f`), which it is before it
    ///   gives up the keyboard. A program that turns the reports on later is told the
    ///   same, as an answer. A screen that has no window already says nothing:
    ///   the program was told when the window went.
    func detach() -> [UInt8] {
        // The relay paints the attaches that wait first (`TerminalRelay`).
        waitingAttaches = 0
        splitter.marksTheEndOfASequence = false
        pictures = nil

        guard hasWindow else {
            return []
        }

        hasWindow = false
        windowMayAnswerUntil = nil

        return setFocus(false)
    }

    /// Whether the terminal counts as having the keyboard.
    ///
    /// - Returns: The report it sends for the change, when a program asked for such.
    func setFocus(_ isFocused: Bool) -> [UInt8] {
        terminal.terminalLock.withLock {
            terminal.setTerminalFocus(isFocused)
        }

        return host.takeSent()
    }

    /// Builds the paint that brings a fresh terminal to where this one is, between what
    /// was read so far and what is read next.
    ///
    /// The terminal is first brought out of any sequence it is in, and half a character
    /// it holds is ended, as U+FFFD in its cells and so in the paint, because the paint
    /// starts a fresh terminal between sequences and the two then read the same bytes. So a sequence the shell was in the middle
    /// of printing, an image or a long clipboard command, is cut short in both. A window
    /// that attaches waits a while for such a sequence to end before it is painted
    /// (`RelayScreen+Attaching.swift`), so that this is rare. A sequence the splitter
    /// still keeps back is not cut, and neither is half a character, which it keeps
    /// back too: neither terminal has read any of it. The rest of a string that was cut
    /// is dropped for both, where the splitter follows it. herdr-core hands a viewer the
    /// half sequence to go on from (`viewers.rs` at `d214843`), which SwiftTerm does not
    /// let be read.
    func paint() -> RelayPaint {
        let paint = paintAsItIs()

        splitter.terminalWasBroughtOutOfItsSequence()

        return paint
    }

    /// Builds the paint where the splitter marked that this terminal is between
    /// sequences: what the splitter knows of what it split after that place stays.
    func paintAsItIs() -> RelayPaint {
        let painter = RelayPainter(terminal: terminal, host: host) { [self] bytes in
            ask(bytes)
        }

        return painter.paint()
    }
}
