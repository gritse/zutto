//
//  RelayScreen.swift
//  Zutto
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
/// How it reads what the shell printed is in `RelayScreen+Reading.swift`. What the
/// window tells it, and the paint it builds for a window's terminal, are in
/// `RelayScreen+Window.swift`, how a window's terminal that attaches waits for its
/// paint in `RelayScreen+Attaching.swift`, the pictures that follow the paint in
/// `RelayScreen+Pictures.swift`, what it learns from the output in
/// `RelayScreen+News.swift`, and how its answers keep their order in
/// `RelayScreen+AnswerOrder.swift`, which is why
/// what follows is not private.
nonisolated final class RelayScreen {
    let terminal: Terminal

    /// What the terminal answers into. The terminal does not keep it alive.
    let host = RelayScreenHost()

    var splitter = RelaySplitter()

    /// Whether a full-screen program had the terminal when that was last told.
    var toldAlternateScreen = false

    /// Whether a window's terminal shows the tab, reads what is handed on, and answers
    /// what this one leaves to it. A session that started its shell by itself has none.
    var hasWindow = true

    /// The colors the window's terminal was last styled with, as far as it said.
    var styledWith: WindowColors?

    /// Until when the window's terminal may still owe the program an answer.
    var windowMayAnswerUntil: Instant?

    /// How many attaches of a window's terminal wait for their paint until this
    /// terminal is out of a sequence it may be in the middle of
    /// (`RelayScreen+Attaching.swift`). Each gets one.
    var waitingAttaches = 0

    /// The paints built where that wait ended, in the middle of what was read: they go
    /// to the window before what was read after it.
    var paintsWhereTheWaitEnded: [RelayPaint] = []

    /// How many bytes of pictures the window that is connected takes with a paint, or 0
    /// for one that takes none (`RelayScreen+Pictures.swift`).
    var pictureLimit = 0

    /// Whether that window's terminal is SwiftTerm, of which more is known than of another:
    /// it takes what puts the pictures in order, and drops one of a program's that is
    /// unfinished when the screen is erased.
    var windowIsSwiftTerm = false {
        didSet {
            splitter.graphics.dropsAtAnErase = windowIsSwiftTerm
        }
    }

    /// The pictures the window's terminal is still to get after its paint, or `nil`
    /// for a window that takes none, and once it has them all.
    var pictures: PictureQueue?

    /// `ST`, which stands in the window's output where a question was answered.
    static let stringTerminator: [UInt8] = [0x1B, 0x5C]

    /// A terminal of the size a window's terminal has before it is laid out.
    ///
    /// It takes the signal of the shell's script at a prompt, which no terminal
    /// knows (`PromptSignal`): the terminal then shows and keeps nothing of it, and
    /// the host is told.
    init() {
        terminal = Terminal(delegate: host, options: TerminalOptions.default)

        terminal.registerOscHandler(code: PromptSignal.code) { [weak host] _ in
            host?.promptSignalled()
        }
    }

    /// How many columns and rows the terminal has.
    var size: (cols: Int, rows: Int) {
        terminal.terminalLock.withLock {
            (terminal.cols, terminal.rows)
        }
    }

    /// Shows bytes that are not the shell's output, such as a message of the app. They
    /// do not pass the splitter, so an escape sequence of the shell that is still
    /// arriving stays whole. An erase among them, as the app's Clear sends, does to
    /// pictures what one of the shell's does: those in placeholder cells stay.
    func show(_ bytes: [UInt8]) {
        var reader = RelaySplitter()

        lookAtThePictures()

        _ = ask(bytes)
        _ = reader.split(bytes[...])
        splitter.erasedTheScreen = reader.erasedTheScreen

        if reader.erasedTheScreen {
            splitter.graphics.screenWasErased()
        }

        dropThePicturesThatChanged()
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
    /// A clipboard read is refused in its place while no window's terminal is there.
    func ask(_ bytes: [UInt8]) -> [UInt8] {
        host.refusesClipboardReads = !hasWindow

        terminal.terminalLock.withLock {
            terminal.feed(byteArray: bytes)
        }

        return host.takeSent()
    }
}
