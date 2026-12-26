//
//  TerminalSession+View.swift
//  Zutto
//

import AppKit
import os
import SwiftTerm

// What is done to the tab's terminal view: it is made ready for the tab, given the
// keyboard, and let go of.

extension TerminalSession {
    private static let viewLogger = Logger(subsystem: "com.secfolder.Zutto", category: "Terminal")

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

        terminal.keyboardTaken = { [weak self] in
            guard let self else {
                return
            }

            onEvent(tab, .focused)
        }

        // Only the focused pane takes the keyboard when it lands in the window; one
        // whose window says nothing of it does, as a tab's always did.
        terminal.takesKeyboardOnArrival = { [weak self] in
            guard let self, let focused = focusedTab() else {
                return true
            }

            return focused == tab
        }

        takeImages(of: terminal)
        takeClipboard(of: terminal)
    }

    /// Has what a program in the view asks of the clipboard reported.
    func takeClipboard(of terminal: any TabTerminal) {
        terminal.clipboardAsked = { [weak self] ask in
            guard let self else {
                return
            }

            onClipboardAsked?(tab, ask)
        }
    }

    /// Has the images a paste in the view would send reported, when the tab sends any.
    func takeImages(of terminal: any TabTerminal) {
        guard onImagesPasted != nil, config.sendsPastedImages else {
            terminal.imagesPasted = nil

            return
        }

        terminal.imagesPasted = { [weak self] trigger, origin in
            guard let self else {
                return
            }

            onImagesPasted?(tab, trigger, origin)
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

    /// Takes a view a tab behind the relay no longer shows off the screen, while the tab
    /// stays open with another view or with none.
    ///
    /// SwiftTerm refuses to close a view that draws with Metal while drawing it has
    /// committed is still under way, and says to try again. That is done once, from
    /// the run loop, and the log says how it went.
    func letGoAfterSwap(_ view: RelayedTerminalView) {
        guard !letGo(of: view) else {
            return
        }

        Self.viewLogger.notice("A terminal view that is still drawing could not be closed yet, and is closed a moment later")

        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                if !view.updateUiClosed() {
                    Self.viewLogger.error("A terminal view that is still drawing could not be closed")
                }
            }
        }
    }

    /// Takes a view the tab no longer shows off the screen, and releases what it holds.
    ///
    /// - Returns: Whether SwiftTerm closed the view's drawing. It does not while
    ///   drawing with Metal is still under way.
    @discardableResult
    func letGo(of terminal: any TabTerminal) -> Bool {
        let window = terminal.window
        let hadFocus = window?.firstResponder === terminal
        let isClosed = terminal.updateUiClosed()

        terminal.removeFromSuperview()

        // AppKit keeps the view that last had keyboard focus until focus moves again, and
        // that kept a closed terminal, with its shell, alive: after the last workspace was
        // closed, no other terminal took focus. Focus is moved once more so AppKit lets the
        // terminal go. A terminal that comes on screen next takes focus as usual.
        if hadFocus {
            window?.makeFirstResponder(nil)
        }

        return isClosed
    }

    /// Gives keyboard focus to the terminal, if the tab has one and it is on screen.
    func focus() {
        guard let terminal else {
            return
        }

        terminal.window?.makeFirstResponder(terminal)
    }
}
