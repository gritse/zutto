//
//  RelayPaint.swift
//  Hangar
//

/// What brings a fresh terminal to where a tab's headless terminal is: its scrollback and
/// screen, its colors, cursor and modes, its title and what programs report. A window's
/// terminal that reads it, and from then on what the shell prints, shows what one that
/// had read everything would show. `RelayPainter` builds it, and says what it leaves out.
///
/// It is not output of the shell: nothing is given back for it.
nonisolated struct RelayPaint: Equatable, Sendable {
    /// What the fresh terminal does, in order: it takes a step's size, as a terminal
    /// that was just made or reset, and then reads the step's bytes.
    ///
    /// There is one step, at the size of the headless terminal, except when a
    /// full-screen program has the terminal and the window's size changed meanwhile.
    /// SwiftTerm leaves the screen behind such a program at its old size until the
    /// program gives the terminal back (`Terminal.swift` 1399–1414 at `6d86d9f`), so that
    /// screen is painted first, at its own size, and the rest at the terminal's.
    var steps: [RelayPaintStep]

    /// What the headless terminal looked like when the paint was built, to compare the
    /// painted terminal with.
    var fingerprint: ScreenFingerprint

    /// The size a terminal has once it has read the paint: the headless terminal's.
    var size: (cols: Int, rows: Int) {
        (steps.last?.cols ?? 0, steps.last?.rows ?? 0)
    }
}
