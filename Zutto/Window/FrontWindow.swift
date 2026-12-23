//
//  FrontWindow.swift
//  Zutto
//

/// Which of the app's windows the person works in: the one that took the keyboard last. What
/// belongs to a window, as a sheet, a popover or the panel its colours are picked in, leaves
/// that one in front.
nonisolated enum FrontWindow: Equatable, Sendable {
    /// Zutto's own, with the tabs.
    case own

    case settings

    /// One that AppKit or Sparkle made, as About Zutto and the window that offers an update.
    case other
}

nonisolated extension WorkspacesState {
    /// What is in front once another window closed, until one that is behind it says that it
    /// took the keyboard: this one, unless it is in the Dock.
    var frontWindowOnceClosed: FrontWindow? {
        isWindowMinimized ? nil : .own
    }
}
