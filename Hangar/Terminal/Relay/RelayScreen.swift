//
//  RelayScreen.swift
//  Hangar
//

import SwiftTerm

/// The headless terminal a tab's output goes through before it reaches the window: a
/// SwiftTerm `Terminal` without a view, as the window's own terminal is one with a view.
///
/// It reads everything the shell prints, and answers the questions programs ask the
/// terminal. A question it answered is left out of what the window gets, because the
/// window's terminal would answer it a second time. A question it has no answer to goes
/// on to the window, which may have one. herdr-core's relay does the same (`relay.rs` at
/// `d214843`).
///
/// Where a question was left out, the window gets `ST`, which no terminal does anything
/// with outside a string. Without it the text before the question and the text after
/// it would reach the window's terminal as one run, and a terminal can read one run
/// differently from two: half a character on each side becomes a whole one.
///
/// An answer counts only when it is to a question that was then kept from the window.
/// What the terminal sends back for anything else, such as the size it reports once a
/// program turned such reports on, is dropped: the window got the same bytes, its
/// terminal is the same emulator, and so it sends the same. That keeps it at one answer
/// each, also where the splitter and the terminal disagree about what a question is.
///
/// While the tab has no window's terminal, nothing goes on to a window, and nobody else
/// answers. Then everything this terminal sends back for what the shell printed goes to
/// the shell: herdr-core's rule (`relay.rs` at `d214843`), for as long as it is needed.
///
/// The screen belongs to whoever feeds it, and is used from one place at a time: the
/// relay's actor.
///
/// What the window tells it, and the paint it builds for a window's terminal, are in
/// `RelayScreen+Window.swift`, which is why what follows is not private.
nonisolated final class RelayScreen {
    let terminal: Terminal

    /// What the terminal answers into. The terminal does not keep it alive.
    let host = RelayScreenHost()

    var splitter = RelaySplitter()

    /// Whether a full-screen program had the terminal when that was last told.
    private var toldAlternateScreen = false

    /// Whether a window's terminal shows the tab, reads what is handed on, and answers
    /// what this one leaves to it.
    var hasWindow = true

    /// `ST`, which stands in the window's output where a question was answered.
    static let stringTerminator: [UInt8] = [0x1B, 0x5C]

    /// A terminal of the size a window's terminal has before it is laid out.
    init() {
        terminal = Terminal(delegate: host, options: TerminalOptions.default)
    }

    /// How many columns and rows the terminal has.
    var size: (cols: Int, rows: Int) {
        terminal.terminalLock.withLock {
            (terminal.cols, terminal.rows)
        }
    }

    /// The title a program gave the terminal, or `nil` when none did.
    var title: String? {
        host.title
    }

    /// What programs report about themselves with the status protocol, OSC 7501.
    var programStatus: [TerminalProgramStatus] {
        host.programStatus
    }

    /// Whether a full-screen program has the terminal, on a screen of its own.
    var isShowingAlternateScreen: Bool {
        terminal.terminalLock.withLock {
            terminal.isCurrentBufferAlternate
        }
    }

    /// What the terminal learned since this was last asked, for the window to be told:
    /// a title, what programs report about themselves, and whether a full-screen
    /// program has the terminal. Empty when nothing of it is new.
    func takeNews() -> [RelayOutput] {
        var news: [RelayOutput] = []

        if let title = host.takeNewTitle() {
            news.append(.titleChanged(title))
        }

        if let records = host.takeNewProgramStatus() {
            news.append(.programStatusChanged(records))
        }

        let isAlternate = isShowingAlternateScreen

        if isAlternate != toldAlternateScreen {
            toldAlternateScreen = isAlternate
            news.append(.alternateScreenChanged(isAlternate))
        }

        return news
    }

    /// Reads the next bytes the shell printed.
    ///
    /// - Returns: What goes on to the window, and the answers that go back to the shell.
    func read(_ bytes: ArraySlice<UInt8>) -> (window: [UInt8], answers: [UInt8]) {
        var window: [UInt8] = []
        var answers: [UInt8] = []

        window.reserveCapacity(bytes.count)

        for piece in splitter.split(bytes) {
            switch piece {
            case .output(let bytes):
                let sent = ask(bytes)

                if hasWindow {
                    window.append(contentsOf: bytes)
                } else {
                    answers.append(contentsOf: sent)
                }

            case .question(let bytes):
                let answer = ask(bytes)

                if !hasWindow {
                    answers.append(contentsOf: answer)
                } else if answer.isEmpty {
                    window.append(contentsOf: bytes)
                } else {
                    window.append(contentsOf: Self.stringTerminator)
                    answers.append(contentsOf: answer)
                }
            }
        }

        return (window, answers)
    }

    /// Shows bytes that are not the shell's output, such as a message of the app. They
    /// do not pass the splitter, so an escape sequence of the shell that is still
    /// arriving stays whole.
    func show(_ bytes: [UInt8]) {
        _ = ask(bytes)
    }

    /// Drops what a program reported about itself, as the window's terminal is told to
    /// when that program is gone.
    func clearProgramStatus() {
        terminal.terminalLock.withLock {
            terminal.clearProgramStatus()
        }
    }

    /// The shell ended: what only a running program keeps up is dropped, as the
    /// window's terminal drops it.
    func shellExited() {
        terminal.terminalLock.withLock {
            terminal.programStatusProcessExited()
            terminal.resetMousePointerShapes()
        }

        _ = host.takeSent()
    }

    /// Gives the terminal bytes to read.
    ///
    /// - Returns: What the terminal sent back for them.
    func ask(_ bytes: [UInt8]) -> [UInt8] {
        terminal.terminalLock.withLock {
            terminal.feed(byteArray: bytes)
        }

        return host.takeSent()
    }
}
