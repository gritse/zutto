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
// else the app shows does: the session is what is gone.

extension RelayedShell {
    /// The session's outputs ended. When the window had not let go of it, the session
    /// is lost: the tab says why, and what its program reported no longer holds.
    func sessionWentAway() {
        guard isReporting, let loss = session.loss else {
            return
        }

        self.loss = loss

        // What only a running program keeps up is dropped, as when a shell ends.
        terminal?.programStatusProcessExited()
        terminal?.resetMousePointerShapes()
        terminal?.endProgressReport()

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

    /// Says in the tab's view why its session is gone.
    private func tellOfLoss() {
        guard let terminal, let loss else {
            return
        }

        terminal.feed(text: "\r\n\(loss.message)\r\n")
    }
}
