//
//  TerminalSession+View.swift
//  Hangar
//

import AppKit
import SwiftTerm

// What is done to the tab's terminal view: it is made ready for the tab, given the
// keyboard, and let go of.

extension TerminalSession {
    /// Makes a view ready for the tab: styles it with the settings, and has it tell
    /// the session about the keys that matter to it.
    func prepare(_ terminal: any TabTerminal) {
        terminal.config = config

        terminal.keyPressed = { [weak self] in
            self?.noteKeyPressed()
        }

        terminal.returnPressed = { [weak self] in
            self?.reportCommandSoon()
        }
    }

    /// Asks for a fresh view for a tab behind the relay, painted from its headless
    /// terminal. The view the tab has shows it until the fresh one took over, which the
    /// session reports. A tab that runs its own shell has no other view to get.
    func reattach() {
        guard let relayed else {
            return
        }

        let fresh = RelayedTerminalView(frame: .zero)

        prepare(fresh)
        relayed.attach(fresh)
    }

    /// Asks to leave a tab behind the relay without a view, which the session reports
    /// once it is so. A tab that runs its own shell keeps its view.
    func detach() {
        relayed?.detach()
    }

    /// Takes a view the tab no longer shows off the screen, and releases what it holds.
    func letGo(of terminal: any TabTerminal) {
        let window = terminal.window
        let hadFocus = window?.firstResponder === terminal

        terminal.updateUiClosed()
        terminal.removeFromSuperview()

        // AppKit keeps the view that last had keyboard focus until focus moves again, and
        // that kept a closed terminal, with its shell, alive: after the last workspace was
        // closed, no other terminal took focus. Focus is moved once more so AppKit lets the
        // terminal go. A terminal that comes on screen next takes focus as usual.
        if hadFocus {
            window?.makeFirstResponder(nil)
        }
    }

    /// Gives keyboard focus to the terminal, if the tab has one and it is on screen.
    func focus() {
        guard let terminal else {
            return
        }

        terminal.window?.makeFirstResponder(terminal)
    }
}
