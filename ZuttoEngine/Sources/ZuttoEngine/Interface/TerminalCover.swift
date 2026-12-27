//
//  TerminalCover.swift
//  ZuttoEngine
//

/// What lies over a tab's terminal: one thing at a time, from one function of what the engine knows, so that no
/// notice is written over by another. Every case is listed here from the start: a screen switches over them
/// without a `default`.
public nonisolated enum TerminalCover: Hashable, Sendable {
    /// The tab is on its way to its session. Slow after 15 s without a picture: offer `tryAgain()`.
    case opening(isSlow: Bool)

    /// The tab's machine is not connected, or the app was left: the last picture stays under it, and nothing typed
    /// is taken. With why while the machine is in trouble, `nil` while it is merely on its way.
    case reconnecting(Trouble?)

    /// Another Zutto shows the tab. Offer `showHere()`: the program then gets this screen's size.
    case shownElsewhere

    /// The tab's session ended. Offer `startAgain()`.
    case ended(WorkspaceTab.Ending)

    /// The tab is no longer in its machine's list, or its machine is no longer listed: leave the screen.
    case gone

    /// The tab could not attach. Word it, and offer `tryAgain()` where that can help.
    case failed(TerminalFailure)

    /// Whether it goes without the person's doing, within a moment as a rule: whoever taps the terminal under it
    /// wants to type there once it is gone. Under any other nothing can be typed until the person did something
    /// else.
    package var passesByItself: Bool {
        switch self {
        case .opening, .reconnecting(nil): true
        case .reconnecting, .shownElsewhere, .ended, .gone, .failed: false
        }
    }
}
