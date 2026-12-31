//
//  ZuttoStore+Terminal.swift
//  ZuttoEngine
//

extension ZuttoStore {
    /// The terminal of a tab, for the tab's own screen: it may be asked for in that screen's `body`, as it connects
    /// nothing and changes nothing a screen observes. One object for one tab while anyone holds it: a screen that
    /// keeps only the id gets the same one while its `TerminalSurface` is there, which holds it. A screen that asks
    /// in `body` and keeps neither the object nor a surface gets a fresh one each time, and loses what the object
    /// alone keeps: `holdsControl`, the wish behind `isFocused`, `refusedInputs`. It is not for a row of a list,
    /// which reads the tab.
    public func terminal(for id: WorkspaceTab.ID) -> TabTerminal {
        showing.terminal(for: id, of: state, in: self)
    }
}

// What a surface of the terminal's library says of itself, by its number, each once
// in a run. An app never says it.

extension TabTerminal {
    /// A surface that shows this terminal came into sight: its tab is open, and
    /// attaches.
    ///
    /// - Parameters:
    ///   - terminals: What makes the views of the surface: the surface brings it, so
    ///     that a store shows a terminal wherever one of its terminals is put on screen.
    ///   - isHidden: Whether its screen hides it.
    package func appeared(in surface: Int, shownBy terminals: any TerminalShowing, isHidden: Bool = false) {
        owner?.tabs.surface(surface, isShownBy: terminals)
        owner?.send(.tab(.surfaceAppeared(surface, id, isHidden: isHidden)))
    }

    /// A surface in sight is hidden by its own screen from now on, or no more.
    package func hid(in surface: Int, _ isHidden: Bool) {
        owner?.send(.tab(.surfaceHid(surface, isHidden)))
    }

    /// A surface went out of sight: a tab that no surface shows any more is let go
    /// of.
    package func disappeared(from surface: Int) {
        owner?.tabs.surfaceWent(surface)
        owner?.send(.tab(.surfaceDisappeared(surface)))
    }

    /// Whether another terminal is of the same store: a surface that is handed one
    /// of another store went out of the first one's sight.
    package func isOfTheSameStore(as other: TabTerminal) -> Bool {
        owner === other.owner
    }

    /// A surface in sight was handed this terminal in place of another.
    package func took(over surface: Int) {
        owner?.send(.tab(.surfaceShows(surface, id)))

        // The way to another tab is over with it, also where nobody says so.
        owner?.tabs.takeKeysAgain()
    }
}
