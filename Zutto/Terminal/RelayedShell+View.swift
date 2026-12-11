//
//  RelayedShell+View.swift
//  Zutto
//

import ZuttoRelay

// The view of a relayed tab's shell: how it is wired to the session, and what the
// session is told about it. How a view is taken away and a fresh one attached is in
// `RelayedShell+Attach.swift`.

extension RelayedShell {
    /// Has the view tell the session what it sends, and this when its size or its
    /// colors may be other ones.
    func wire(_ view: RelayedTerminalView) {
        view.refusesTyping = refusesTyping
        view.onInput = { [weak self, weak session] bytes in
            guard self?.refusesTyping != true else {
                return
            }

            session?.write(bytes)
        }

        view.onResize = { [weak self] in
            self?.windowResized()
        }

        view.onRestyle = { [weak self] in
            self?.windowRestyled()
        }
    }

    /// The view tells nothing about its size and its colors any more.
    ///
    /// - Parameter keepingInput: Whether what the view sends still reaches the session.
    ///   A view answers a hop to the main queue after it was fed
    ///   (`AppleTerminalView.swift` 2139–2155 at `6d86d9f`), so the one that was just
    ///   fed its last output has answers on their way.
    func unwire(_ view: RelayedTerminalView, keepingInput: Bool) {
        view.onResize = {}
        view.onRestyle = {}

        if !keepingInput {
            view.onInput = { _ in }
        }
    }

    // MARK: To the session

    /// Tells the session the size the view's terminal has now, if it is another one
    /// than it was told. Without a view the session keeps the size it has.
    func windowResized() {
        guard let size = terminal?.terminalSize, size != toldSize else {
            return
        }

        toldSize = size
        session.resize(to: size)
    }

    /// Tells the session the colors in effect while the tab has no view, which tells
    /// them otherwise: a tab that was detached, or found again and not shown yet. The
    /// session takes them only when they are other ones, as what a program set stays.
    func takeColorsInEffect(_ colors: WindowColors) {
        guard terminal == nil, waiting == nil, isReporting, loss == nil, colors != toldColors else {
            return
        }

        toldColors = colors
        session.restyle(colors, ifChanged: true)
    }

    /// Tells the session the colors the view was styled with. It is told every time,
    /// because styling takes back whatever a program had set.
    func windowRestyled() {
        guard let colors = terminal?.windowColors else {
            return
        }

        toldColors = colors
        session.restyle(colors, ifChanged: false)
    }
}
