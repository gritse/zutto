//
//  RelayPaint.swift
//  Zutto
//

/// What brings a fresh terminal to where a tab's headless terminal is: its scrollback and
/// screen, its colors, cursor and modes, its title and what programs report. A window's
/// terminal that reads it, and from then on what the shell prints, shows what one that
/// had read everything would show. `RelayPainter` builds it, and says what it leaves out.
///
/// It is not output of the shell: nothing is given back for it.
public nonisolated struct RelayPaint: Equatable, Sendable {
    /// What the fresh terminal does, in order: it takes a step's size, as a terminal
    /// that was just made or reset, and then reads the step's bytes.
    ///
    /// There is one step, at the size of the headless terminal, except when a
    /// full-screen program has the terminal and the window's size changed meanwhile.
    /// SwiftTerm leaves the screen behind such a program at its old size until the
    /// program gives the terminal back (`Terminal.swift` 1399–1414 at `6d86d9f`), so that
    /// screen is painted first, at its own size, and the rest at the terminal's.
    public var steps: [RelayPaintStep]

    /// The title a program gave the terminal, or `nil` when none did.
    ///
    /// This and the next two are what the session tells the window as they change
    /// (`RelayOutput`), as they are when the paint is built. A window that was there all
    /// along knows them. One that knows nothing of the session, as an app that was just
    /// started does (issue 57), has all of it with the paint. They come as values, and
    /// not as changes: a program that finished long ago did not finish now.
    public var title: String?

    /// What programs report about themselves.
    public var programStatus: [RelayProgramStatus]

    /// Whether a full-screen program has the terminal.
    public var isShowingAlternateScreen: Bool

    /// What the headless terminal looked like when the paint was built, to compare the
    /// painted terminal with. `nil` when the two cannot be compared: the numbers are
    /// made of what one build of SwiftTerm writes for a screen, and a window with
    /// another build has none of the session's to hold against its own.
    public var fingerprint: ScreenFingerprint?

    /// The parts of the fingerprint a terminal that read the paint is not expected to
    /// agree in.
    public var uncompared: [ScreenFingerprint.Part] = []

    package init(
        steps: [RelayPaintStep],
        title: String? = nil,
        programStatus: [RelayProgramStatus],
        isShowingAlternateScreen: Bool,
        fingerprint: ScreenFingerprint? = nil,
        uncompared: [ScreenFingerprint.Part] = []
    ) {
        self.steps = steps
        self.title = title
        self.programStatus = programStatus
        self.isShowingAlternateScreen = isShowingAlternateScreen
        self.fingerprint = fingerprint
        self.uncompared = uncompared
    }
}
