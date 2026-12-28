//
//  SurfaceController+Keyboard.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import UIKit

// Who has the keyboard: what is presented over the surface, the keyboard a
// terminal is owed, and what the engine gives back by itself.

extension SurfaceController {
    /// Whether a sheet or a cover is presented over the surface: the topmost
    /// screen that is presented in its window is not the one the surface is in. A
    /// surface whose own screen is presented, as a terminal's page in a sheet, is
    /// not covered.
    var isCovered: Bool {
        guard let own = viewIfLoaded, var top = own.window?.rootViewController else {
            return false
        }

        while let presented = top.presentedViewController {
            top = presented
        }

        return !own.isDescendant(of: top.view)
    }

    /// Gives a terminal's view the keyboard, or takes it away, on the person's or
    /// a screen's word: from whatever has it. Under a sheet or a cover it is not
    /// taken from there: the terminal is owed it, and has it once what was presented
    /// is gone.
    func focus(_ view: PhoneTerminalView, _ wanted: Bool) {
        guard view.superview === viewIfLoaded, view.window != nil else {
            return
        }

        guard wanted else {
            owesKeyboard = false

            if view.isFirstResponder {
                _ = view.resignFirstResponder()
            }

            return
        }

        guard !view.isFirstResponder else {
            return
        }

        guard isCovered else {
            owesKeyboard = false
            _ = view.becomeFirstResponder()

            return
        }

        oweKeyboard()
    }

    /// Gives a terminal's view the keyboard its tab's terminal is to have, by the
    /// engine itself: only if nothing else in the window has it, and once nothing
    /// is presented over the surface.
    func restoreFocus(to view: PhoneTerminalView) {
        guard view.superview === viewIfLoaded, view.window != nil, !view.isFirstResponder else {
            return
        }

        guard isCovered else {
            payKeyboard(to: view)

            return
        }

        oweKeyboard()
    }

    /// The terminal is owed the keyboard, and has it once what is presented over
    /// the surface is gone.
    private func oweKeyboard() {
        owesKeyboard = true

        guard settlingKeyboard == nil else {
            return
        }

        settlingKeyboard = Task { [weak self] in
            while await self?.keyboardIsStillOwed() == true {}

            self?.settlingKeyboard = nil
        }
    }

    /// One look, a moment later: whether the debt still stands under something that
    /// covers the surface. Uncovered, it is paid.
    private func keyboardIsStillOwed() async -> Bool {
        guard (try? await Task.sleep(for: .milliseconds(200))) != nil, owesKeyboard, isInSight else {
            return false
        }

        guard !isCovered else {
            return true
        }

        if let terminal = hosted.last {
            payKeyboard(to: terminal)
        }

        owesKeyboard = false

        return false
    }

    /// Gives the terminal the keyboard, if nothing else in the window has it. A
    /// text field of the screen that took it meanwhile keeps it, and the wish went
    /// with it: the engine never takes the keyboard from where the person put it.
    ///
    /// The keyboard is on its way from here, and the surface holds its sizes until
    /// it is shown: back from another screen that had the keyboard, UIKit takes
    /// that one away first and brings this one a third of a second later, and the
    /// surface stood as high as without a keyboard long enough to tell its session
    /// that size, and the lower one right after.
    private func payKeyboard(to terminal: PhoneTerminalView) {
        owesKeyboard = false

        guard !terminal.isFirstResponder else {
            return
        }

        // The view of the tab that was shown before is nobody, for the moment it still has the keyboard.
        if let other = terminal.window?.firstResponderInside, other !== terminal, (other as? PhoneTerminalView)?.isOnItsWayOut != true {
            terminal.onFocus(false)

            return
        }

        if terminal.becomeFirstResponder() {
            awaitKeyboard()
        }
    }
}

extension UIView {
    /// The view that has the keyboard, among this one and those inside it.
    var firstResponderInside: UIView? {
        if isFirstResponder {
            return self
        }

        for inner in subviews {
            if let found = inner.firstResponderInside {
                return found
            }
        }

        return nil
    }
}

#endif
