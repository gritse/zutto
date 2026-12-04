//
//  RelayedShell+Loss.swift
//  Hangar
//

import SwiftTerm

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

        dropWhatAProgramKeptUp()
        takeBackWhatTheProgramSet()

        if !programStatus.isEmpty {
            programStatus = []
            onProgramStatus(nil)
        }

        isAlternateScreen = false

        // No paint comes any more. A tab without a view gets the one that waited for
        // it, unpainted, so that there is somewhere to say what happened. A tab with
        // a view keeps it, with what it shows.
        let fresh = waiting

        waiting = nil
        awaitedPaints = 0

        guard terminal == nil, let fresh else {
            tellOfLoss()

            return
        }

        showLoss(in: fresh)
    }

    /// A fresh view for a tab whose session is lost shows what happened, at once: there
    /// is no session to paint it.
    func showLoss(in fresh: RelayedTerminalView) {
        terminal = fresh

        tellOfLoss()
        onAttach()
    }

    /// Takes back, in the view, what the program that had the terminal set and never
    /// took back, because it went with the session: the screen of a full-screen
    /// program, the colors and the style it was printing in, and the mouse it was
    /// reading. Without this the line that says what happened would be written into
    /// an editor's screen, in its colors, and a click would still be sent to nobody.
    ///
    /// The screen is left only when a full-screen program had it: leaving it also puts
    /// the cursor back where it was saved, which is nowhere when nothing saved it
    /// (`Terminal.swift` 7216–7227 at `6d86d9f`). The style is reset after that,
    /// because the cursor comes back with the style it was saved with.
    private func takeBackWhatTheProgramSet() {
        guard let terminal else {
            return
        }

        let leaveAlternateScreen = isAlternateScreen ? "\u{1B}[?1049l" : ""
        let resetStyle = "\u{1B}[0m"
        let stopReadingTheMouse = "\u{1B}[?9;1000;1002;1003l"

        terminal.feed(text: leaveAlternateScreen + resetStyle + stopReadingTheMouse)
    }

    /// Says in the tab's view why its session is gone.
    private func tellOfLoss() {
        guard let terminal, let loss else {
            return
        }

        terminal.feed(text: "\r\n\(loss.message)\r\n")
    }
}
