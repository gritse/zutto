//
//  RelayedShell+Loss.swift
//  Hangar
//

import SwiftTerm
import HangarRelay

// A tab whose session is gone: its process could not be started, went away, or cannot
// be spoken to. The tab says so in its terminal and stays open. Nothing falls back to
// a session inside the app.
//
// The message goes straight to the view, and not through the session as everything
// else the app shows does: the session is what is gone. So does what takes back what
// the program in the tab had set: it went without taking it back itself.

extension RelayedShell {
    /// The session's outputs ended. When the window had not let go of it, the session
    /// is lost: the tab says why, and what its program reported no longer holds.
    func sessionWentAway() {
        guard isReporting, let loss = session.loss else {
            return
        }

        self.loss = loss

        // A connection the window takes up again leaves the last screen as it was,
        // a full-screen program's too, which the tab shows dimmed until then.
        let isTakenUpAgain = loss == .connectionLost && session.reconnectsWhenLost

        dropWhatAProgramKeptUp()

        if !isTakenUpAgain {
            takeBackWhatTheProgramSet()
        }

        if !programStatus.isEmpty {
            programStatus = []
            onProgramStatus(nil)
        }

        isAlternateScreen = false

        // No paint comes any more, so a view that waited for one is not painted. A
        // tab with a view keeps it, and says there what happened. A tab without one
        // says nothing yet: it reports the loss, and is handed a view to say it in
        // when its state asks for one (`attach`), unless a new session takes the
        // place of the one that is gone.
        waiting = nil
        awaitedPaints = 0

        if !isTakenUpAgain {
            tellOfLoss()
        }

        onLoss(loss)
    }

    /// A fresh view for a tab whose session is lost shows what happened, at once: there
    /// is no session to paint it.
    func showLoss(in fresh: RelayedTerminalView) {
        terminal = fresh

        tellOfLoss()
        onAttach(nil, nil)
    }

    /// Takes back, in the view, what the program that had the terminal set and never
    /// took back, because it went with the session: the screen of a full-screen
    /// program, the colors and the style it was printing in, the mouse it was reading,
    /// and the cursor it hid. Without this the line that says what happened would be
    /// written into an editor's screen, in its colors, and a click would still be sent
    /// to nobody.
    ///
    /// Whether there is a screen to leave is asked of the view itself, which is what
    /// is fed here: what the session last told is about the headless terminal, and
    /// can be a moment ahead of the view. It is left only then, because leaving it
    /// also puts the cursor back where it was saved (`Terminal.swift` 7216–7227 at
    /// `6d86d9f`). The style is reset after that: the cursor comes back with the
    /// style it was saved with.
    private func takeBackWhatTheProgramSet() {
        guard let terminal else {
            return
        }

        let isOnAlternateScreen = terminal.terminalInputStateSnapshot()?.isAlternateBuffer ?? false
        let leaveAlternateScreen = isOnAlternateScreen ? "\u{1B}[?1049l" : ""
        let resetStyle = "\u{1B}[0m"
        let stopReadingTheMouse = "\u{1B}[?9;1000;1002;1003l"
        let showCursor = "\u{1B}[?25h"

        terminal.feed(text: leaveAlternateScreen + resetStyle + stopReadingTheMouse + showCursor)
    }

    /// Says in the tab's view why its session is gone, on a line of its own with
    /// nothing below it.
    ///
    /// What is below the cursor is erased first. A program that draws on the shell's
    /// screen, as Claude Code does, has rows of its own there, and the line would be
    /// written across them. So would it after a full-screen program that took the
    /// screen without saving the cursor, with `?47h` or `?1047h`: leaving its screen
    /// then puts the cursor at the top, on what the shell showed before.
    private func tellOfLoss() {
        guard let terminal, let loss else {
            return
        }

        let eraseBelow = "\u{1B}[J"

        // Broken between words at the view's width: the terminal itself breaks a
        // line that is too long wherever it ends, in the middle of a word.
        let lines = loss.message(onThisMac: isOnThisMac).wrapped(toWidth: terminal.terminalSize.cols)

        terminal.feed(text: "\r\n\(eraseBelow)\(lines.joined(separator: "\r\n"))\r\n")
    }
}
